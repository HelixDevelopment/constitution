package main

// CON-584 round "S1" (structural budget): the residue detection is a class of
// checks that search bytes and cells in particular encodings and offsets, and
// loses to a layout nobody enumerated. These tests pin the class, not an
// instance: any byte offset, both UTF-16 byte orders, Unicode case folding,
// index shape, and an unconditional rebuild. The K-tests and the split-layout
// probes were written by the reviewer of that round and are adopted here.

import (
	"bytes"
	"encoding/hex"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
	"unicode/utf16"
)

const s1Success = "no occurrence found in the schema text"

func s1Utf16(s string, be bool, off int) []byte {
	b := bytes.Repeat([]byte{0x7f}, off)
	for _, c := range utf16.Encode([]rune(s)) {
		if be {
			b = append(b, byte(c>>8), byte(c))
		} else {
			b = append(b, byte(c), byte(c>>8))
		}
	}
	return b
}

// maskBytesHold: the layout-independent core, pinned directly.
func TestMaskS1BytesHoldAnyOffsetAnyOrderAnyCase(t *testing.T) {
	for _, name := range []string{fakeAccount, "\u0111or\u0111ewx"} {
		re := maskNameRE(name)
		variants := []string{name, strings.ToUpper(name), strings.ToUpper(string([]rune(name)[:1])) + string([]rune(name)[1:])}
		for _, v := range variants {
			for _, be := range []bool{false, true} {
				for off := 0; off < 5; off++ {
					for _, tail := range []int{0, 1, 3} {
						b := append(s1Utf16(v, be, off), bytes.Repeat([]byte{0x7e}, tail)...)
						if !maskBytesHold(b, re) {
							t.Errorf("UTF-16 be=%v off=%d tail=%d variant %q not found", be, off, tail, v)
						}
					}
				}
			}
			if !maskBytesHold(append([]byte("zz/"), []byte(v+"/x")...), re) {
				t.Errorf("UTF-8 variant %q not found", v)
			}
		}
		// negative controls: another name, the name with one letter changed, empty, 1 byte
		for _, other := range []string{"bobnobody", string([]rune(name)[:len([]rune(name))-1]) + "q", ""} {
			for _, be := range []bool{false, true} {
				if maskBytesHold(s1Utf16(other, be, 1), re) || maskBytesHold([]byte(other), re) {
					t.Errorf("negative control %q found", other)
				}
			}
		}
		if maskBytesHold(nil, re) || maskBytesHold([]byte{0x41}, re) {
			t.Error("tiny input found")
		}
	}
}

// The shortest name the verb accepts (3 characters) in an exactly sized buffer.
func TestMaskS1BytesHoldShortestName(t *testing.T) {
	re := maskNameRE("abc")
	for _, be := range []bool{false, true} {
		for off := 0; off < 2; off++ {
			if !maskBytesHold(s1Utf16("ABC", be, off), re) {
				t.Errorf("be=%v off=%d: an exact buffer holding the 3-character name was not matched", be, off)
			}
		}
	}
	if maskBytesHold(s1Utf16("ab", false, 0), re) {
		t.Error("2 characters matched")
	}
}

// K1: an unplanned change of a blob to another blob of the same length must be
// refused by the final-state verification.
func TestMaskS1K1BlobSameLengthSeam(t *testing.T) {
	r := r4Seam(t, []string{`CREATE TABLE zz_b(b BLOB)`, `INSERT INTO zz_b VALUES (X'0102')`},
		`UPDATE zz_b SET b=X'0103'`)
	mk3Refused(t, r, "K1")
}

// s1SplitBlob drives a UTF-16 name inside a blob of a user table, one layout per tail
// length. Such a blob is refused up front by the plan (S2-6: maskBytesHold, any order,
// any offset), whatever the page layout would later do to it: exit 1, nothing written,
// the blob still holds the name. The layout loop keeps the sizes of the earlier rounds
// (the overflow-page band) so a plan that reads a prefix only is caught. Where the
// decoded check must read such a cell (it cannot reach it through the verb any more) is
// pinned by s2StatSplit.
func s1SplitBlob(t *testing.T, be bool, pad int, tails []int, _ int) {
	t.Helper()
	needle := s1Utf16(fakeAccount, be, 0)
	hexNeedle := hex.EncodeToString(needle)
	for _, tail := range tails {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		blob := append(s1Utf16(fakeAccount, be, pad), bytes.Repeat([]byte{0x7e}, tail)...)
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_blob(b BLOB)`, `INSERT INTO zz_blob VALUES (X'`+hex.EncodeToString(blob)+`')`); err != nil {
			t.Fatal(err)
		}
		r := mk3Apply(t, dbPath)
		still := mk3Q(t, dbPath, `SELECT instr(b, X'`+hexNeedle+`') > 0 FROM zz_blob`)
		if still != "1" {
			t.Fatalf("the blob no longer holds the name (%s): the verb changed a blob", still)
		}
		mk3Refused(t, r, "a UTF-16 blob, pad "+strconv.Itoa(pad)+" tail "+strconv.Itoa(tail))
		if strings.Contains(r.out, s1Success) || !strings.Contains(r.out, "zz_blob") {
			t.Errorf("pad=%d tail=%d: no success line expected and the refusal must name zz_blob: %q", pad, tail, r.out)
		}
	}
}

// S1-1: odd offset (a non-NUL byte before the name), split over an overflow page.
func TestMaskS1OddOffsetUTF16BlobAcrossSplit(t *testing.T) {
	var tails []int
	for tail := 4071; tail <= 4090; tail += 3 {
		tails = append(tails, tail)
	}
	s1SplitBlob(t, false, 501, tails, 3)
	s1SplitBlob(t, true, 501, tails, 3)
}

// K2 (blob of 4096 bytes or more, even offset) and K3 (odd total length).
func TestMaskS1K2EvenOffsetSplitLargeBlob(t *testing.T) {
	var tails []int
	for tail := 4060; tail <= 4100; tail += 4 {
		tails = append(tails, tail)
	}
	s1SplitBlob(t, false, 500, tails, 2)
}

func TestMaskS1K3EvenOffsetSplitOddLength(t *testing.T) {
	var tails []int
	for tail := 4061; tail <= 4101; tail += 4 {
		tails = append(tails, tail)
	}
	s1SplitBlob(t, false, 500, tails, 2)
}

// A short blob read from offset 1 and a name in a blob of an odd length.
func TestMaskS1ShortOddOffsetBlob(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	blob := append(s1Utf16(fakeAccount, false, 1), 0x7e)
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz_blob(b BLOB)`, `INSERT INTO zz_blob VALUES (X'`+hex.EncodeToString(blob)+`')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "a short UTF-16 blob at an odd offset")
	if strings.Contains(r.out, s1Success) {
		t.Errorf("no success line expected: %q", r.out)
	}
}

// S1-2: an expression index and a partial index are refused, on a dry run too,
// with the file untouched; a plain column index (the tracker has 25) is accepted.
func TestMaskS1ExpressionAndPartialIndexRefused(t *testing.T) {
	codes := make([]string, 0, len(fakeAccount))
	for _, c := range []byte(fakeAccount) {
		codes = append(codes, strconv.Itoa(int(c)))
	}
	expr := `(k || char(` + strings.Join(codes, ",") + `) || tail)`
	cases := []struct{ name, ddl, want string }{
		{"expression", `CREATE INDEX zz_ix_e ON zz_ix` + expr, "zz_ix_e"},
		{"expression-lower", `CREATE INDEX zz_ix_l ON zz_ix(lower(k))`, "zz_ix_l"},
		{"partial", `CREATE INDEX zz_ix_p ON zz_ix(k) WHERE tail <> ''`, "zz_ix_p"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, `CREATE TABLE zz_ix(k TEXT, tail TEXT)`,
				`INSERT INTO zz_ix VALUES ('`+strings.Repeat("q", 400)+`', '`+strings.Repeat("z", 3000)+`')`, c.ddl); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			mk3Refused(t, r, c.name)
			if !strings.Contains(r.out, c.want) || !strings.Contains(r.out, "index") {
				t.Errorf("the refusal does not name the index %s: %q", c.want, r.out)
			}
		})
	}
	t.Run("plain-index-accepted", func(t *testing.T) {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_ix(k TEXT, tail TEXT)`, `INSERT INTO zz_ix VALUES ('a','b')`,
			`CREATE INDEX zz_ix_plain ON zz_ix(k, tail)`, `CREATE UNIQUE INDEX zz_ix_u ON zz_ix(tail)`); err != nil {
			t.Fatal(err)
		}
		r := mk3Apply(t, dbPath)
		if r.code != exitOK {
			t.Errorf("plain indexes refused: exit %d %q", r.code, r.out)
		}
	})
}

// A dry run refuses the odd index as well (the gate runs before any plan).
func TestMaskS1ExpressionIndexRefusedOnDryRun(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz_ix(k TEXT)`, `INSERT INTO zz_ix VALUES ('a')`, `CREATE INDEX zz_ix_e ON zz_ix(lower(k))`); err != nil {
		t.Fatal(err)
	}
	before, _ := os.ReadFile(dbPath)
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	after, _ := os.ReadFile(dbPath)
	if code != exitUsage || !bytes.Equal(before, after) || !strings.Contains(out, "zz_ix_e") {
		t.Errorf("dry run: exit %d changed=%v out=%q", code, !bytes.Equal(before, after), out)
	}
}

// S1-5 / K4 / S3: a non-ASCII account name; the zero-cell path; a freed page holds
// the given, the upper-case or a title-case form. Under --apply the file is always
// rebuilt, so none survives, and the run ends with exit 0.
func TestMaskS1NonASCIIFreedPageCaseVariants(t *testing.T) {
	acct := "\u0111or\u0111ewx"
	for _, tc := range []struct{ name, text string }{
		{"given", acct}, {"upper", "\u0110OR\u0110EWX"}, {"title", "\u0110or\u0111ewx"}, {"mixed", "\u0111OR\u0111eWX"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dbPath := newTestDB(t)
			if code := addCmd([]string{"--db", dbPath, "--id", "WIT-931", "--title", "freed page probe",
				"--description", "a sufficiently long description that clears the floor", "Task", "Low"}); code != exitOK {
				t.Fatalf("add exited %d", code)
			}
			if err := mk3Raw(t, dbPath, `PRAGMA secure_delete=OFF`, `CREATE TABLE zz_tmp(v TEXT)`,
				`INSERT INTO zz_tmp VALUES ('`+strings.Repeat("p", 5000)+` /home/`+tc.text+`/x `+strings.Repeat("p", 5000)+`')`,
				`DELETE FROM zz_tmp`); err != nil {
				t.Fatal(err)
			}
			before, _ := os.ReadFile(dbPath)
			if !bytes.Contains(before, []byte(tc.text)) {
				t.Fatal("control needle: the freed page does not hold the form before the run")
			}
			out, code := maskCapture(t, []string{"--db", dbPath, "--account", acct, "--apply"})
			after, _ := os.ReadFile(dbPath)
			if code != exitOK || bytes.Contains(after, []byte(tc.text)) {
				t.Errorf("exit %d, file still holds the form=%v: %q", code, bytes.Contains(after, []byte(tc.text)), out)
			}
			if !re(acct).Match(before) || re(acct).Match(after) {
				t.Errorf("Unicode-folded search: before=%v after=%v", re(acct).Match(before), re(acct).Match(after))
			}
		})
	}
}

func re(name string) *regexp.Regexp { return maskNameRE(name) }

// The rebuild is unconditional under --apply: a zero-cell run leaves no freed page.
func TestMaskS1ZeroCellRunStillRebuilds(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `PRAGMA secure_delete=OFF`, `CREATE TABLE zz_tmp(v TEXT)`,
		`INSERT INTO zz_tmp VALUES ('`+strings.Repeat("p", 9000)+`')`, `DELETE FROM zz_tmp`, `DROP TABLE zz_tmp`); err != nil {
		t.Fatal(err)
	}
	// no cell holds the name: the plan is empty
	if free := mk3Q(t, dbPath, `SELECT freelist_count FROM pragma_freelist_count`); free == "0" || strings.HasPrefix(free, "ERR") {
		// pragma table-valued form may be unavailable; fall back to the pragma
		free = mk3Q(t, dbPath, `PRAGMA freelist_count`)
		if free == "0" {
			t.Fatal("control: the fixture has no freed page")
		}
	}
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", "nobody-here-xyz", "--apply"})
	if code != exitOK || !strings.Contains(out, s1Success) {
		t.Fatalf("exit %d: %q", code, out)
	}
	if free := mk3Q(t, dbPath, `SELECT freelist_count FROM pragma_freelist_count`); free != "0" {
		t.Errorf("freelist_count after a zero-cell --apply = %q, want 0", free)
	}
}

// The raw search is the last gate: bytes the decoded content does not hold (here
// appended by the seam after the rebuild, in each encoding, at an odd offset, in
// another case, and in a sidecar) end the run with exit 4 and no success line.
func TestMaskS1RawSearchIsTheLastGate(t *testing.T) {
	for _, tc := range []struct {
		name  string
		write func(path string)
	}{
		{"utf8-tail", func(p string) { appendFile(t, p, []byte("zz"+strings.ToUpper(fakeAccount))) }},
		{"utf16le-odd-offset", func(p string) { appendFile(t, p, s1Utf16(fakeAccount, false, 1)) }},
		{"utf16be-odd-offset", func(p string) { appendFile(t, p, s1Utf16(fakeAccount, true, 1)) }},
		{"journal-sidecar", func(p string) { os.WriteFile(p+"-journal", []byte("x"+fakeAccount), 0o600) }},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			maskAfterRebuild = tc.write
			defer func() { maskAfterRebuild = nil }()
			r := mk3Apply(t, dbPath)
			if r.code != exitMaskResidue || strings.Contains(r.out, s1Success) || !strings.Contains(r.out, "bytes of") {
				t.Errorf("exit %d, want %d with a raw-bytes message and no success line: %q", r.code, exitMaskResidue, r.out)
			}
		})
	}
}

func appendFile(t *testing.T, p string, b []byte) {
	t.Helper()
	f, err := os.OpenFile(p, os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	if _, err := f.Write(b); err != nil {
		t.Fatal(err)
	}
}

// The name is data, never a pattern: regular-expression characters in it match
// themselves only, and a name that is not a valid expression does not panic.
func TestMaskS1NameIsQuoted(t *testing.T) {
	re := maskNameRE("ali.ce+wonder")
	if !maskBytesHold([]byte("/home/ALI.CE+WONDER/x"), re) {
		t.Error("the name itself was not found")
	}
	for _, other := range []string{"/home/aliXce+wonder/x", "/home/alice+wonder/x", "/home/ali.cewonder/x", "/home/ali.ceewonder/x"} {
		if maskBytesHold([]byte(other), re) {
			t.Errorf("%q matched as a pattern", other)
		}
	}
	if !maskBytesHold([]byte("x(y)"), maskNameRE("x(y)")) || maskBytesHold([]byte("xy"), maskNameRE("x(y)")) {
		t.Error("parenthesis name is not matched literally")
	}
}
