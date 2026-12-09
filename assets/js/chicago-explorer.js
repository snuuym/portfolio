/* Chicago community explorer: reads pre-aggregated JSON/GeoJSON only. */
(function () {
  "use strict";
  var root = document.getElementById("explorer");
  if (!root) return;
  var base = root.getAttribute("data-base");
  var DEFAULT = { period: "2024", metric: "crash_count" };
  var PALETTE = ["#fff7bc", "#fee391", "#fec44f", "#fe9929", "#ec7014", "#cc4c02", "#8c2d04"];
  var NODATA = "#d9d9d9";
  // Fixed breakpoints (lower bounds) so one colour always means one value range.
  var BREAKS = {
    crash_count: { year: [0, 250, 500, 1000, 2000, 3500, 5000], all: [0, 2000, 4000, 8000, 14000, 22000, 30000] },
    severe_crash_count: { year: [0, 5, 10, 20, 40, 70, 100], all: [0, 30, 60, 120, 250, 450, 650] },
    severe_share: { year: [0, 0.01, 0.015, 0.02, 0.025, 0.03, 0.04], all: [0, 0.01, 0.015, 0.02, 0.025, 0.03, 0.04] }
  };
  var METRICS = {
    crash_count: { label: "Total crashes", unit: "crashes" },
    severe_crash_count: { label: "Fatal/incapacitating-injury crashes", unit: "crashes" },
    severe_share: { label: "Severe-crash share", unit: "% of crashes with known severity" }
  };
  var state = { period: DEFAULT.period, metric: DEFAULT.metric, selected: null };
  var byKey = {}, names = {}, layers = {}, geo, map, geoLayer;
  var $ = function (id) { return document.getElementById(id); };
  var fmtN = function (v) { return v == null ? "no data" : v.toLocaleString("en-US"); };
  var fmtP = function (v) { return v == null ? "no data" : (v * 100).toFixed(2) + "%"; };

  function fail(msg) {
    var f = $("ex-fallback"); if (f) f.hidden = false;
    var e = $("ex-error"); if (e) { e.hidden = false; e.textContent = msg; }
  }
  Promise.all([fetch(base + "communities.geojson"), fetch(base + "community_metrics.json")]).then(function (r) {
    if (!r[0].ok || !r[1].ok) throw new Error("Data files could not be loaded.");
    return Promise.all([r[0].json(), r[1].json()]);
  }).then(function (d) { geo = d[0]; init(d[1]); }).catch(function (e) { fail("Interactive map unavailable (" + e.message + "). The static figure below shows the default view."); });

  function init(cm) {
    cm.rows.forEach(function (r) { byKey[r.community_id + "|" + r.period] = r; });
    geo.features.forEach(function (f) { names[f.properties.community_id] = f.properties.community_name; });
    $("ex-period").innerHTML = ["2018", "2019", "2020", "2021", "2022", "2023", "2024", "2018-2024"].map(function (p) {
      return '<option value="' + p + '">' + (p === "2018-2024" ? "All years (2018–2024)" : p) + "</option>";
    }).join("");
    var ids = Object.keys(names).sort(function (a, b) { return names[a].localeCompare(names[b]); });
    $("ex-community").innerHTML = '<option value="">None selected</option>' + ids.map(function (i) { return '<option value="' + i + '">' + title(names[i]) + "</option>"; }).join("");
    map = L.map("ex-map", { scrollWheelZoom: false, dragging: !L.Browser.mobile, tap: false, zoomControl: true, attributionControl: true });
    geoLayer = L.geoJSON(geo, {
      style: function () { return { weight: 1, color: "#fff", fillOpacity: 0.9 }; },
      onEachFeature: function (f, layer) {
        var id = f.properties.community_id; layers[id] = layer;
        layer.on("click", function () { select(id); });
        layer.bindTooltip(title(f.properties.community_name), { sticky: true });
      }
    }).addTo(map);
    map.fitBounds(geoLayer.getBounds());
    $("ex-period").onchange = function () { state.period = this.value; render(); };
    $("ex-community").onchange = function () { select(this.value || null); };
    Array.prototype.forEach.call(document.querySelectorAll('input[name="ex-metric"]'), function (el) {
      el.onchange = function () { if (this.checked) { state.metric = this.value; render(); } };
    });
    $("ex-reset").onclick = function () {
      state = { period: DEFAULT.period, metric: DEFAULT.metric, selected: null };
      $("ex-period").value = DEFAULT.period; $("ex-community").value = "";
      document.querySelector('input[name="ex-metric"][value="crash_count"]').checked = true; render(); map.fitBounds(geoLayer.getBounds());
    };
    $("ex-period").value = state.period;
    var fb = $("ex-fallback"); if (fb) fb.hidden = true;
    render();
  }
  function title(s) { return s.toLowerCase().replace(/\b\w/g, function (c) { return c.toUpperCase(); }); }
  function select(id) { state.selected = id; $("ex-community").value = id || ""; render(); }
  function val(id) { var r = byKey[id + "|" + state.period]; return r ? r[state.metric] : null; }
  // Value used for map shading: shares from small samples are shown as "no data" grey, matching the legend.
  function shade(id) {
    var r = byKey[id + "|" + state.period];
    return state.metric === "severe_share" && r && r.small_sample ? null : val(id);
  }
  function colour(v) {
    if (v == null) return NODATA;
    var b = BREAKS[state.metric][state.period === "2018-2024" ? "all" : "year"], i = 0;
    for (var k = 0; k < b.length; k++) if (v >= b[k]) i = k; return PALETTE[i];
  }
  function fmtV(v) { return state.metric === "severe_share" ? fmtP(v) : fmtN(v); }
  function ranked() {
    return Object.keys(names).filter(function (id) {
      var r = byKey[id + "|" + state.period]; if (!r) return false;
      if (state.metric === "severe_share") return r.severe_share != null && !r.small_sample;
      return true;
    }).sort(function (a, b) {
      var d = val(b) - val(a); return d !== 0 ? d : parseInt(a, 10) - parseInt(b, 10);
    });
  }
  function render() {
    var m = METRICS[state.metric], per = state.period === "2018-2024" ? "2018–2024" : state.period;
    $("ex-title").textContent = m.label + " by community area, " + per;
    $("ex-unit").textContent = "Unit: " + m.unit + ". Population: recorded, geolocated crashes (CPD jurisdiction).";
    Object.keys(layers).forEach(function (id) {
      var v = shade(id), sel = id === state.selected;
      layers[id].setStyle({ fillColor: colour(v), weight: sel ? 3 : 1, color: sel ? "#000" : "#fff", fillOpacity: 0.9 });
      if (sel) layers[id].bringToFront();
    });
    legend(); table(); summary();
  }
  function legend() {
    var b = BREAKS[state.metric][state.period === "2018-2024" ? "all" : "year"], html = "";
    for (var i = 0; i < b.length; i++) {
      var lo = b[i], hi = b[i + 1], f = function (x) { return state.metric === "severe_share" ? (x * 100).toFixed(1) + "%" : x.toLocaleString("en-US"); };
      html += '<span class="lg"><i style="background:' + PALETTE[i] + '"></i>' + (hi == null ? f(lo) + "+" : f(lo) + "–" + f(hi)) + "</span>";
    }
    html += '<span class="lg"><i style="background:' + NODATA + '"></i>no data / small sample (ratio)</span>';
    $("ex-legend").innerHTML = html;
  }
  function table() {
    var r = ranked().slice(0, 10), note = state.metric === "severe_share" ? "Communities with fewer than 100 crashes of known severity are excluded from this ranking." : "";
    $("ex-ranking").innerHTML = "<caption>Top 10 by " + METRICS[state.metric].label.toLowerCase() + "</caption><thead><tr><th scope='col'>#</th><th scope='col'>Community</th><th scope='col'>" + (state.metric === "severe_share" ? "Share" : "Crashes") + "</th></tr></thead><tbody>" +
      r.map(function (id, i) {
        return "<tr" + (id === state.selected ? ' aria-current="true" class="sel"' : "") + "><td>" + (i + 1) + "</td><td><button type='button' data-id='" + id + "'>" + title(names[id]) + "</button></td><td>" + fmtV(val(id)) + "</td></tr>";
      }).join("") + "</tbody>";
    $("ex-note").textContent = note;
    Array.prototype.forEach.call($("ex-ranking").querySelectorAll("button"), function (b) { b.onclick = function () { select(b.getAttribute("data-id")); }; });
  }
  function summary() {
    var el = $("ex-summary"), id = state.selected;
    if (!id) { el.innerHTML = "<p>Select a community on the map, in the list, or in the table to see its numbers.</p>"; return; }
    var r = byKey[id + "|" + state.period], rk = ranked().indexOf(id);
    var rankTxt = rk >= 0 ? "Rank " + (rk + 1) + " of " + ranked().length : (state.metric === "severe_share" ? "Not ranked (small sample)" : "Not ranked");
    var ci = r.share_ci_low == null ? "" : " (95% Wilson interval " + fmtP(r.share_ci_low) + "–" + fmtP(r.share_ci_high) + ")";
    el.innerHTML = "<h4>" + title(names[id]) + "</h4><p>" + rankTxt + " on “" + METRICS[state.metric].label + "”.</p><dl>" +
      "<dt>Crashes</dt><dd>" + fmtN(r.crash_count) + "</dd><dt>Fatal/incapacitating-injury crashes</dt><dd>" + fmtN(r.severe_crash_count) + "</dd>" +
      "<dt>Crashes with known severity (denominator)</dt><dd>" + fmtN(r.severity_known_count) + "</dd><dt>Severity unknown</dt><dd>" + fmtN(r.severity_unknown_count) + "</dd>" +
      "<dt>Severe-crash share</dt><dd>" + fmtP(r.severe_share) + ci + (r.small_sample ? ' <span class="badge">small sample</span>' : "") + "</dd></dl>";
  }
})();
