// Read-only: pi's OWN package resource filter (DefaultPackageManager.collectPackageResources / applyPackageFilter)
// on an installed package. usage: node pkg_filter.mjs <piPackageDir> <installedPath> '<filter-json or "null">'
const [pk, installed, fjson] = process.argv.slice(2);
const { DefaultPackageManager } = await import(pk + "/dist/core/package-manager.js");
const pm = Object.create(DefaultPackageManager.prototype);
const acc = pm.createAccumulator();
const filter = JSON.parse(fjson);
pm.collectPackageResources(installed, acc, filter === null ? undefined : filter, { source: "x", scope: "user", origin: "package" });
const ext = [...acc.extensions.entries()].map(([p, v]) => ({ path: p.replace(installed + "/", ""), enabled: v.enabled }));
console.log(JSON.stringify({ enabled_extensions: ext.filter(e => e.enabled).length, extensions: ext }));
