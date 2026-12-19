// mask_btree_gate.go — the layout-independent last gate of mask-account-paths
// (CON-584, structural round 4).
//
// The decoded check reads the columns a table DECLARES and the raw search needs
// the name contiguous in the file; a b-tree that splits a value over a page
// boundary, an overflow chain, or a record field no column reads (S3-1) hides the
// name from both. This gate does not depend on the schema or on where the pages
// break: it reads the file git stores as SQLite wrote it. It walks every b-tree
// from page 1 (the schema table) and from every root page the schema table lists,
// reassembles the payload of every cell across its overflow chain, and searches
// each payload (the whole record: header, every field, declared or not) and the
// unused bytes of every page with maskBytesHold. Every page of the file must be
// accounted for: a page no tree and no overflow chain reaches (a free page, a
// stale page) is itself a reason not to certify the file, because its bytes were
// never read.
//
// Format facts used (SQLite file format, https://www.sqlite.org/fileformat2.html):
// the page size is the big-endian 16-bit value at offset 16 (1 means 65536), the
// reserved bytes per page at 20; page 1 starts with a 100-byte header, so its
// b-tree header is at offset 100; b-tree page types are 0x02 (index interior),
// 0x05 (table interior), 0x0a (index leaf), 0x0d (table leaf); cell payloads that
// do not fit locally continue on a chain of overflow pages (4-byte next pointer,
// then payload bytes).
package main

import (
	"encoding/binary"
	"fmt"
	"os"
	"regexp"
)

// maskBtreeResidue returns where the file at path still holds the name, "" when
// nowhere. An error means the file could not be certified (it could not be read, or
// is not a well-formed database file); the caller treats that as exit 4.
func maskBtreeResidue(path string, nameRE *regexp.Regexp) (string, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return "", fmt.Errorf("cannot re-read %s: %w", path[len(path)-len(baseName(path)):], err)
	}
	return btreeResidue(raw, nameRE)
}

func baseName(p string) string {
	for i := len(p) - 1; i >= 0; i-- {
		if p[i] == '/' {
			return p[i+1:]
		}
	}
	return p
}

type btreeFile struct {
	b       []byte
	ps      int // page size
	usable  int // page size minus the reserved bytes
	npages  int
	reached []bool
	nameRE  *regexp.Regexp
	found   string
}

func btreeResidue(raw []byte, nameRE *regexp.Regexp) (string, error) {
	if len(raw) < 100 || string(raw[:16]) != "SQLite format 3\x00" {
		return "", fmt.Errorf("not a SQLite database file")
	}
	f := &btreeFile{b: raw, nameRE: nameRE}
	f.ps = int(binary.BigEndian.Uint16(raw[16:18]))
	if f.ps == 1 {
		f.ps = 65536
	}
	if f.ps < 512 || f.ps&(f.ps-1) != 0 {
		return "", fmt.Errorf("invalid page size %d", f.ps)
	}
	f.usable = f.ps - int(raw[20])
	if f.usable < 480 {
		return "", fmt.Errorf("invalid usable page size %d", f.usable)
	}
	if len(raw)%f.ps != 0 {
		return "", fmt.Errorf("file size %d is not a multiple of the page size %d", len(raw), f.ps)
	}
	f.npages = len(raw) / f.ps
	f.reached = make([]bool, f.npages+1)
	if n := binary.BigEndian.Uint32(raw[36:40]); n != 0 {
		return fmt.Sprintf("the main file holds %d free page(s) whose bytes were never read", n), nil
	}
	roots := []uint32{1}
	seenRoot := map[uint32]bool{}
	for len(roots) > 0 {
		root := roots[0]
		roots = roots[1:]
		if seenRoot[root] {
			return "", fmt.Errorf("root page %d is listed twice", root)
		}
		seenRoot[root] = true
		more, err := f.walkTree(root, root == 1)
		if err != nil {
			return "", err
		}
		if f.found != "" {
			return f.found, nil
		}
		roots = append(roots, more...)
	}
	// Every page must be read: tree pages and overflow pages above, plus the pages
	// that hold no data (pointer map, lock-byte page).
	if binary.BigEndian.Uint32(raw[52:56]) != 0 {
		for _, p := range ptrmapPages(f.npages, f.usable, f.ps) {
			f.reached[p] = true
		}
	}
	if lb := lockBytePage(f.ps); lb <= f.npages {
		f.reached[lb] = true
	}
	for p := 1; p <= f.npages; p++ {
		if !f.reached[p] {
			return fmt.Sprintf("page %d, which no b-tree and no overflow chain reaches, so its bytes were never read", p), nil
		}
	}
	return "", nil
}

func (f *btreeFile) page(p uint32) ([]byte, error) {
	if p < 1 || int(p) > f.npages {
		return nil, fmt.Errorf("page %d is outside the file (%d pages)", p, f.npages)
	}
	if f.reached[p] {
		return nil, fmt.Errorf("page %d is reached twice (a cycle or a shared page)", p)
	}
	f.reached[p] = true
	return f.b[(int(p)-1)*f.ps : int(p)*f.ps], nil
}

// hold records the first place the name is found.
func (f *btreeFile) hold(b []byte, where string) {
	if f.found == "" && maskBytesHold(b, f.nameRE) {
		f.found = where
	}
}

func varint(b []byte) (uint64, int, bool) {
	var v uint64
	for i := 0; i < 9; i++ {
		if i >= len(b) {
			return 0, 0, false
		}
		if i == 8 {
			return v<<8 | uint64(b[i]), 9, true
		}
		v = v<<7 | uint64(b[i]&0x7f)
		if b[i]&0x80 == 0 {
			return v, i + 1, true
		}
	}
	return 0, 0, false
}

// walkTree reads every page of one b-tree and the overflow chains of its cells.
// For the schema table (master) it returns the root pages the schema lists.
func (f *btreeFile) walkTree(root uint32, master bool) ([]uint32, error) {
	var roots []uint32
	stack := []uint32{root}
	for len(stack) > 0 {
		pn := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		data, err := f.page(pn)
		if err != nil {
			return nil, err
		}
		hoff := 0
		if pn == 1 {
			hoff = 100
		}
		typ := data[hoff]
		leaf := typ == 0x0a || typ == 0x0d
		hsz := 8
		if !leaf {
			if typ != 0x02 && typ != 0x05 {
				return nil, fmt.Errorf("page %d has no b-tree page type (%#x)", pn, typ)
			}
			hsz = 12
		}
		ncell := int(binary.BigEndian.Uint16(data[hoff+3 : hoff+5]))
		ptrEnd := hoff + hsz + 2*ncell
		if ptrEnd > f.usable {
			return nil, fmt.Errorf("page %d: cell pointer array runs past the page", pn)
		}
		slack := make([]byte, len(data))
		copy(slack, data)
		for i := 0; i < ptrEnd; i++ {
			slack[i] = 0
		}
		where := fmt.Sprintf("page %d", pn)
		for i := 0; i < ncell; i++ {
			off := int(binary.BigEndian.Uint16(data[hoff+hsz+2*i:]))
			if off < ptrEnd || off >= f.usable {
				return nil, fmt.Errorf("page %d: cell %d starts outside the cell area", pn, i)
			}
			end, payload, child, err := f.cell(data, off, typ)
			if err != nil {
				return nil, fmt.Errorf("page %d cell %d: %w", pn, i, err)
			}
			for j := off; j < end; j++ {
				slack[j] = 0
			}
			if child != 0 {
				stack = append(stack, child)
			}
			if payload != nil {
				f.hold(payload, where+", a cell payload (overflow chains reassembled)")
				if master && typ == 0x0d {
					r, err := masterRoot(payload)
					if err != nil {
						return nil, fmt.Errorf("page %d cell %d: %w", pn, i, err)
					}
					if r > 0 {
						roots = append(roots, r)
					}
				}
			}
		}
		f.hold(slack, where+", in bytes no cell uses")
		if f.found != "" {
			return nil, nil
		}
		if !leaf {
			stack = append(stack, binary.BigEndian.Uint32(data[hoff+8:hoff+12]))
		}
	}
	return roots, nil
}

// cell parses the cell at off of a page of type typ and returns where it ends in
// the page, its payload (nil for a table interior cell), and its left child.
func (f *btreeFile) cell(data []byte, off int, typ byte) (end int, payload []byte, child uint32, err error) {
	pos := off
	if typ == 0x05 || typ == 0x02 {
		if pos+4 > f.usable {
			return 0, nil, 0, fmt.Errorf("child pointer past the page")
		}
		child = binary.BigEndian.Uint32(data[pos:])
		pos += 4
	}
	if typ == 0x05 { // table interior: child and row id, no payload
		_, n, ok := varint(data[pos:f.usable])
		if !ok {
			return 0, nil, 0, fmt.Errorf("bad row id")
		}
		return pos + n, nil, child, nil
	}
	size, n, ok := varint(data[pos:f.usable])
	if !ok || size > uint64(len(f.b)) {
		return 0, nil, 0, fmt.Errorf("bad payload size")
	}
	pos += n
	if typ == 0x0d {
		_, n, ok := varint(data[pos:f.usable])
		if !ok {
			return 0, nil, 0, fmt.Errorf("bad row id")
		}
		pos += n
	}
	p := int(size)
	u := f.usable
	x := u - 35
	if typ != 0x0d {
		x = (u-12)*64/255 - 23
	}
	m := (u-12)*32/255 - 23
	local := p
	if p > x {
		local = m + (p-m)%(u-4)
		if local > x {
			local = m
		}
	}
	if pos+local > u {
		return 0, nil, 0, fmt.Errorf("payload runs past the page")
	}
	payload = make([]byte, 0, p)
	payload = append(payload, data[pos:pos+local]...)
	end = pos + local
	if local < p {
		if end+4 > u {
			return 0, nil, 0, fmt.Errorf("overflow pointer past the page")
		}
		next := binary.BigEndian.Uint32(data[end:])
		end += 4
		for remaining := p - local; remaining > 0; {
			od, err := f.page(next)
			if err != nil {
				return 0, nil, 0, fmt.Errorf("overflow chain: %w", err)
			}
			take := remaining
			if take > u-4 {
				take = u - 4
			}
			payload = append(payload, od[4:4+take]...)
			remaining -= take
			next = binary.BigEndian.Uint32(od[0:4])
			f.hold(od[4+take:], "an overflow page, in bytes its payload does not use")
			if remaining == 0 && next != 0 {
				return 0, nil, 0, fmt.Errorf("overflow chain longer than its payload")
			}
			if remaining > 0 && next == 0 {
				return 0, nil, 0, fmt.Errorf("overflow chain shorter than its payload")
			}
		}
	}
	return end, payload, child, nil
}

// masterRoot returns the root page a schema-table record names (its fourth
// column), 0 for a record that has none.
func masterRoot(rec []byte) (uint32, error) {
	hs, n, ok := varint(rec)
	if !ok || hs > uint64(len(rec)) {
		return 0, fmt.Errorf("bad schema record header")
	}
	var types []uint64
	for pos := n; pos < int(hs); {
		t, k, ok := varint(rec[pos:int(hs)])
		if !ok {
			return 0, fmt.Errorf("bad schema record header")
		}
		types = append(types, t)
		pos += k
	}
	if len(types) < 4 {
		return 0, fmt.Errorf("schema record has %d columns, want 5", len(types))
	}
	size := func(t uint64) int {
		switch {
		case t <= 4:
			return int(t)
		case t == 5:
			return 6
		case t == 6 || t == 7:
			return 8
		case t >= 12 && t%2 == 0:
			return int(t-12) / 2
		case t >= 13:
			return int(t-13) / 2
		}
		return 0
	}
	pos := int(hs)
	for _, t := range types[:3] {
		pos += size(t)
	}
	t := types[3]
	switch {
	case t == 8:
		return 0, nil
	case t == 9:
		return 1, nil
	case t >= 1 && t <= 6:
		w := size(t)
		if pos+w > len(rec) {
			return 0, fmt.Errorf("schema record truncated")
		}
		var v int64
		for i := 0; i < w; i++ {
			v = v<<8 | int64(rec[pos+i])
		}
		if w < 8 && rec[pos]&0x80 != 0 {
			v -= 1 << (8 * uint(w))
		}
		if v < 0 || v > 1<<31 {
			return 0, fmt.Errorf("schema record names root page %d", v)
		}
		return uint32(v), nil
	}
	return 0, fmt.Errorf("schema record root page column has type %d", t)
}

// lockBytePage is the page that holds SQLite's lock byte (PENDING_BYTE, offset
// 2^30): it holds no data and no b-tree reaches it.
func lockBytePage(ps int) int { return 1073741824/ps + 1 }

// ptrmapPages lists the pointer-map pages of an auto_vacuum file of npages pages,
// following SQLite's ptrmapPageno: every usable/5+1 pages from page 2, and a
// pointer-map page that would fall on the lock-byte page moves to the next page
// (the lock-byte page itself is then not a pointer-map page). The spacing uses the
// USABLE size (page size minus the reserved bytes), not the page size.
func ptrmapPages(npages, usable, ps int) []int {
	per := usable/5 + 1
	var out []int
	for k := 0; ; k++ {
		p := 2 + k*per
		if p > npages {
			return out
		}
		if p == lockBytePage(ps) {
			p++
		}
		if p <= npages {
			out = append(out, p)
		}
	}
}
