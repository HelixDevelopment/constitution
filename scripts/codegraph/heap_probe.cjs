'use strict';
// heap_probe.cjs - preloaded by codegraph_safe.sh into the bulk indexer (NODE_OPTIONS --require).
// Records the PEAK used heap of the MAIN isolate (process.memoryUsage().heapUsed, sampled every
// second and at exit) as JSON {"peak_heap_used_kb": N, "samples": M} to $CG_SAFE_HEAP_PROBE_OUT
// (write-temp-then-rename), also on SIGTERM / SIGINT (re-raised afterwards). Worker threads are skipped: their memory is part of the process RSS,
// which codegraph_safe.sh measures separately (VmHWM), so native = peak RSS - peak main heap.
// No output when CG_SAFE_HEAP_PROBE_OUT is unset. Never throws into the host program; the timer is
// unref'd, so it never keeps the indexer alive.
(function () {
  let out;
  try {
    if (!require('worker_threads').isMainThread) return;
    out = process.env.CG_SAFE_HEAP_PROBE_OUT;
  } catch (e) { return; }
  if (!out) return;
  const fs = require('fs');
  let peak = 0;
  let samples = 0;
  function sample() {
    try {
      const u = process.memoryUsage().heapUsed;
      samples += 1;
      if (u > peak) peak = u;
    } catch (e) { /* ignore */ }
  }
  function flush() {
    sample();
    try {
      const tmp = out + '.tmp' + process.pid;
      fs.writeFileSync(tmp, JSON.stringify({ peak_heap_used_kb: Math.ceil(peak / 1024), samples: samples }) + '\n');
      fs.renameSync(tmp, out);
    } catch (e) { /* never break the indexer */ }
  }
  const t = setInterval(flush, 1000);
  if (t.unref) t.unref();
  process.on('exit', flush);
  // Node runs no 'exit' handlers on a fatal signal: flush on SIGTERM / SIGINT, then, when this probe is the
  // only listener, restore the default action and re-raise so the process still terminates by that signal.
  ['SIGTERM', 'SIGINT'].forEach(function (sig) {
    function onSig() {
      flush();
      if (process.listenerCount(sig) === 1) {
        process.removeListener(sig, onSig);
        try { process.kill(process.pid, sig); } catch (e) { process.exit(128 + (sig === 'SIGTERM' ? 15 : 2)); }
      }
    }
    try { process.on(sig, onSig); } catch (e) { /* signal not supported here */ }
  });
  sample();
})();
