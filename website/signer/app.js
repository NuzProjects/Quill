(() => {
  const $ = (id) => document.getElementById(id);
  const picked = { ipa: [], p12: [], prov: [] };
  const extensions = { ipa: /\.ipa$/i, p12: /\.(p12|pfx)$/i, prov: /\.mobileprovision$/i };
  let worker = null, resultURL = null;

  const size = (n) => n >= 1048576 ? (n / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(n / 1024)) + " KB";
  const count = (n) => `${n} ${n === 1 ? "device" : "devices"}`;
  const status = (text, error) => { $("status").textContent = text; $("status").classList.toggle("error", !!error); };

  function choose(kind, files) {
    const list = [...files].filter((f) => extensions[kind].test(f.name));
    if (!list.length) return;
    picked[kind] = kind === "prov" ? list : list.slice(0, 1);
    const drop = document.querySelector(`[data-for="${kind}"]`);
    drop.classList.add("filled");
    drop.querySelector("small").textContent = picked[kind].length > 1
      ? `${picked[kind].length} profiles`
      : `${picked[kind][0].name} (${size(picked[kind][0].size)})`;
    if (kind === "prov") describeProfiles();
    reset();
  }

  function reset() {
    $("result").hidden = true;
    const ready = picked.ipa.length && picked.p12.length && picked.prov.length;
    $("sign").disabled = !ready || !!worker;
    if (!worker) status(ready ? "Ready to sign." : "Add all three files to start.");
  }

  // A provisioning profile is a signed wrapper around a plain XML property list.
  async function describeProfiles() {
    const box = $("profile-info");
    box.textContent = "";
    for (const file of picked.prov) {
      const text = new TextDecoder("utf-8").decode(await file.arrayBuffer());
      const xml = text.slice(text.indexOf("<?xml"), text.indexOf("</plist>") + 8);
      const dict = new DOMParser().parseFromString(xml, "application/xml").querySelector("plist > dict");
      const value = (key) => [...(dict ? dict.children : [])].find((e) => e.tagName === "key" && e.textContent === key)?.nextElementSibling;
      const line = document.createElement("div");
      if (!value("ExpirationDate")) {
        line.className = "warn";
        line.textContent = `${file.name} does not look like a provisioning profile.`;
      } else {
        const expires = new Date(value("ExpirationDate").textContent);
        const name = document.createElement("b");
        name.textContent = value("Name")?.textContent || file.name;
        const devices = value("ProvisionsAllDevices") ? "all devices" : count(value("ProvisionedDevices")?.children.length || 0);
        const when = document.createElement("span");
        const date = expires.toLocaleDateString(undefined, { year: "numeric", month: "long", day: "numeric" });
        when.textContent = expires < new Date() ? `expired ${date}` : `expires ${date}`;
        if (expires < new Date()) when.className = "warn";
        line.append(name, ` · ${value("TeamName")?.textContent || "Unknown team"} · ${devices} · `, when);
      }
      box.append(line);
    }
    box.hidden = false;
  }

  for (const kind of Object.keys(picked)) {
    $(kind).addEventListener("change", (e) => choose(kind, e.target.files));
  }

  // Files can be dropped on a box, or anywhere on the form; each goes to the box it fits.
  const form = $("form");
  form.addEventListener("dragover", (e) => {
    e.preventDefault();
    document.querySelectorAll(".drop").forEach((d) => d.classList.toggle("over", d.contains(e.target)));
  });
  form.addEventListener("dragleave", (e) => { if (!form.contains(e.relatedTarget)) document.querySelectorAll(".drop").forEach((d) => d.classList.remove("over")); });
  form.addEventListener("drop", (e) => {
    e.preventDefault();
    document.querySelectorAll(".drop").forEach((d) => d.classList.remove("over"));
    for (const kind of Object.keys(picked)) choose(kind, e.dataTransfer.files);
  });

  function finish() {
    worker.terminate();
    worker = null;
    $("bar").hidden = true;
    $("sign").disabled = false;
  }

  function explain(log) {
    if (/mac verify|PKCS12|can't load p12|private key/i.test(log)) return "The certificate could not be opened. Check the password.";
    if (/provision/i.test(log)) return "The profile does not work with this certificate. Use the pair that came together.";
    if (/unzip failed|payload/i.test(log)) return "That file is not a valid IPA.";
    if (/memory|allocation/i.test(log)) return "This app is too large for the browser. Try a computer, or sign it with Quill.";
    return "Signing failed. Open the signing log for details.";
  }

  form.addEventListener("submit", (event) => {
    event.preventDefault();
    if (worker) return;
    let log = "";
    if (resultURL) URL.revokeObjectURL(resultURL);
    $("result").hidden = true;
    $("log").textContent = "";
    $("logbox").hidden = false;
    $("sign").disabled = true;
    $("bar").hidden = false;
    status("Signing. Keep this tab open.");

    worker = new Worker("/signer/worker.js");
    const fail = (message) => { finish(); status(explain(log + message), true); };
    worker.onerror = (e) => fail(e.message || "");
    worker.onmessage = ({ data }) => {
      if (data.type === "log") {
        log += data.line + "\n";
        $("log").textContent = log;
        return;
      }
      if (data.type === "error") return fail(data.message);
      finish();
      const blob = new Blob([data.buffer], { type: "application/octet-stream" });
      resultURL = URL.createObjectURL(blob);
      const name = picked.ipa[0].name.replace(/\.ipa$/i, "") + "-signed.ipa";
      $("download").href = resultURL;
      $("download").download = name;
      $("result-info").textContent = `${name} (${size(blob.size)})`;
      $("result").hidden = false;
      status("Done.");
    };
    const options = {};
    for (const id of ["name", "bundleId", "version"]) options[id] = $(id).value.trim();
    for (const id of ["files", "removeExtensions", "removeWatch", "removeDeviceLimit"]) options[id] = $(id).checked;
    worker.postMessage({ ipa: picked.ipa[0], p12: picked.p12[0], profiles: picked.prov, password: $("password").value, options });
  });

  const reveals = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window) {
    const io = new IntersectionObserver((entries) => entries.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } }), { threshold: 0.12 });
    reveals.forEach((e) => io.observe(e));
  } else {
    reveals.forEach((e) => e.classList.add("in"));
  }
})();
