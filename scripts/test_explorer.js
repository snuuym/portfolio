// 无浏览器的行为测试：桩 DOM/Leaflet 运行 chicago-explorer.js，触发真实事件处理器并断言。
// 不能替代浏览器检查（布局、触摸、键盘焦点未覆盖）。
const fs = require("fs"), path = require("path"), assert = require("assert");
const D = path.join(__dirname, "../assets/chicago-road-safety/data/");
const read = (f) => JSON.parse(fs.readFileSync(D + f, "utf8"));
const rows = read("community_metrics.json").rows, ids = read("communities.geojson").features.map(f => f.properties.community_id);
const row = (id, p) => rows.find(r => r.community_id === id && r.period === p);

const radios = ["crash_count", "severe_crash_count", "severe_share"].map(v => ({ value: v, checked: v === "crash_count", onchange: null }));
let tableButtons = [];
const els = {};
const mk = (id) => els[id] = els[id] || { id, innerHTML: "", textContent: "", value: "", hidden: false, onchange: null, onclick: null,
  getAttribute: () => "BASE/",
  querySelectorAll() { tableButtons = [...this.innerHTML.matchAll(/data-id='(\d+)'/g)].map(m => ({ id: m[1], onclick: null, getAttribute: () => m[1] })); return tableButtons; } };
global.document = { getElementById: mk,
  querySelectorAll: (sel) => sel === 'input[name="ex-metric"]' ? radios : [],
  querySelector: (sel) => radios.find(r => sel.includes('value="' + r.value + '"')) };
const layers = {};
global.L = { Browser: { mobile: false }, map: () => ({ fitBounds() {} }),
  geoJSON: (g, o) => { g.features.forEach(f => { const l = { handlers: {}, on(e, fn) { l.handlers[e] = fn; }, bindTooltip() {}, setStyle(s) { l.style = s; }, bringToFront() {} };
    layers[f.properties.community_id] = l; o.onEachFeature(f, l); }); return { addTo() { return this; }, getBounds() {} }; } };
global.fetch = (u) => Promise.resolve({ ok: true, json: () => Promise.resolve(read(u.replace("BASE/", ""))) });
require("../assets/js/chicago-explorer.js");

const setPeriod = (p) => { mk("ex-period").value = p; mk("ex-period").onchange.call(mk("ex-period")); };
const setMetric = (m) => { radios.forEach(r => r.checked = r.value === m); const r = radios.find(x => x.value === m); r.onchange.call(r); };
const pick = (id) => { mk("ex-community").value = id; mk("ex-community").onchange.call(mk("ex-community")); };
const rankedIds = () => tableButtons.map(b => b.id);
const GREY = "#d9d9d9";

setTimeout(() => {
  assert(radios.every(r => typeof r.onchange === "function"), "metric listeners registered");
  let combos = 0;
  for (const p of ["2018", "2019", "2020", "2021", "2022", "2023", "2024", "2018-2024"]) for (const m of radios.map(r => r.value)) {
    setPeriod(p); setMetric(m);
    const eligible = ids.filter(id => m !== "severe_share" || (row(id, p).severe_share !== null && !row(id, p).small_sample));
    const expected = eligible.sort((a, b) => row(b, p)[m] - row(a, p)[m] || Number(a) - Number(b)).slice(0, 10);
    assert.deepStrictEqual(rankedIds(), expected, "ranking " + p + " " + m);
    for (const id of ids) {
      const grey = layers[id].style.fillColor === GREY, small = m === "severe_share" && (row(id, p).small_sample || row(id, p).severe_share === null);
      assert.strictEqual(grey, small, `shading ${p} ${m} community ${id}`);
    }
    const label = { crash_count: "Total crashes", severe_crash_count: "Fatal/incapacitating", severe_share: "Severe-crash share" }[m];
    assert(mk("ex-title").textContent.startsWith(label), "title " + m);
    combos++;
  }
  // 小样本社区的摘要与排名
  const small = rows.find(r => r.small_sample && r.period !== "2018-2024");
  setPeriod(small.period); setMetric("severe_share"); pick(small.community_id);
  assert(mk("ex-summary").innerHTML.includes("Not ranked (small sample)") && mk("ex-summary").innerHTML.includes("small sample</span>"), "small sample summary");
  // 地图点击、表格按钮、非 Top10 选择、重置
  setMetric("crash_count"); setPeriod("2024");
  layers["8"].handlers.click(); assert.strictEqual(mk("ex-community").value, "8"); assert.strictEqual(layers["8"].style.color, "#000");
  const b = tableButtons[2]; b.onclick(); assert.strictEqual(mk("ex-community").value, b.id, "table selection");
  const last = ids.slice().sort((a, c) => row(a, "2024").crash_count - row(c, "2024").crash_count)[0];
  pick(last); assert(mk("ex-summary").innerHTML.includes("Rank 77 of 77") && !rankedIds().includes(last), "outside top 10 keeps rank");
  setMetric("severe_share"); setPeriod("2019"); mk("ex-reset").onclick();
  assert.strictEqual(mk("ex-period").value, "2024"); assert(radios[0].checked); assert.strictEqual(mk("ex-community").value, "");
  assert(mk("ex-title").textContent === "Total crashes by community area, 2024"); assert(mk("ex-summary").innerHTML.startsWith("<p>Select a community"));
  console.log(`explorer behaviour tests passed (${combos} period x metric combinations)`);
}, 300);
setTimeout(() => {}, 600);
process.on("uncaughtException", (e) => { console.error("FAIL", e.message); process.exit(1); });
