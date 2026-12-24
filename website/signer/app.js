(() => {
  const $ = (id) => document.getElementById(id);
  const picked = { ipa: [], p12: [], prov: [] };
  const extensions = { ipa: /\.ipa$/i, p12: /\.(p12|pfx)$/i, prov: /\.mobileprovision$/i };
  let worker = null, resultURL = null, resultBlob = null, busy = false;
  let quillMode = false, quillFile = null, canInstall = false, meta = null, profileID = "";
  const isiOS = /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  // iOS can only filter types it knows. It knows .p12; listing .ipa or .mobileprovision can grey
  // out the right file, so those two pickers allow everything and choose() turns wrong files away.
  if (isiOS) ["ipa", "prov"].forEach((id) => $(id).removeAttribute("accept"));
  const wanted = { ipa: "an .ipa file", p12: "a .p12 file", prov: "a .mobileprovision file" };

  // A renamed file has the right name and the wrong contents.
  async function looksRight(kind, file) {
    const start = new Uint8Array(await file.slice(0, 4).arrayBuffer());
    if (kind === "ipa") return start[0] === 0x50 && start[1] === 0x4b;
    if (kind === "p12") return start[0] === 0x30;
    return (await file.text()).includes("<plist");
  }

  const size = (n) => n >= 1048576 ? (n / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(n / 1024)) + " KB";
  const count = (n) => `${n} ${n === 1 ? "device" : "devices"}`;
  const status = (text, error) => { $("status").textContent = text; $("status").classList.toggle("error", !!error); };

  function reject(kind, message) {
    picked[kind] = [];
    const row = document.querySelector(`[data-for="${kind}"]`);
    row.classList.remove("filled");
    row.querySelector("small").textContent = message;
    row.querySelector("small").classList.add("warn");
    row.querySelector(".pick-btn").textContent = "Choose";
    if (kind === "prov") { $("profile-info").textContent = ""; profileID = ""; }
    reset();
  }

  // dropped: files dragged onto the form go to whichever row they fit, so others are ignored.
  async function choose(kind, files, dropped) {
    const all = [...files];
    if (!all.length) return;
    const list = all.filter((f) => extensions[kind].test(f.name));
    if (!list.length) {
      if (!dropped) reject(kind, `${all[0].name} is not ${wanted[kind]}.`);
      return;
    }
    for (const file of list) {
      if (!(await looksRight(kind, file))) return reject(kind, `${file.name} is damaged or not really ${wanted[kind]}.`);
    }
    picked[kind] = kind === "prov" ? list : list.slice(0, 1);
    const drop = document.querySelector(`[data-for="${kind}"]`);
    drop.querySelector(".pick-btn").textContent = "Change";
    drop.classList.add("filled");
    drop.querySelector("small").classList.remove("warn");
    drop.querySelector("small").textContent = picked[kind].length > 1
      ? `${picked[kind].length} profiles`
      : `${picked[kind][0].name} (${size(picked[kind][0].size)})`;
    if (kind === "prov") describeProfiles();
    reset();
  }

  function reset() {
    $("result").hidden = true;
    const ready = (quillMode || picked.ipa.length) && picked.p12.length && picked.prov.length;
    $("sign").disabled = !ready || busy;
    if (!busy) status(ready ? "" : quillMode ? "Add your certificate and profile." : "Add all three files to start.");
  }

  // A provisioning profile is a signed wrapper around a plain XML property list.
  async function describeProfiles() {
    const box = $("profile-info");
    box.textContent = "";
    profileID = "";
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
        name.style.display = "block";
        name.textContent = value("Name")?.textContent || file.name;
        const devices = value("ProvisionsAllDevices") ? "all devices" : count(value("ProvisionedDevices")?.children.length || 0);
        const when = document.createElement("span");
        const date = expires.toLocaleDateString(undefined, { year: "numeric", month: "long", day: "numeric" });
        when.textContent = expires < new Date() ? `Expired ${date}` : `Expires ${date}`;
        if (expires < new Date()) when.className = "warn";
        const entitlements = value("Entitlements");
        const appID = [...(entitlements ? entitlements.children : [])].find((e) => e.textContent === "application-identifier")?.nextElementSibling?.textContent || "";
        profileID = appID.slice(appID.indexOf(".") + 1);
        const team = document.createElement("div");
        team.textContent = `${value("TeamName")?.textContent || "Unknown team"}, ${devices}`;
        when.style.display = "block";
        line.append(name, team, when);
      }
      box.append(line);
    }
  }

  for (const kind of Object.keys(picked)) {
    $(kind).addEventListener("change", (e) => {
      choose(kind, [...e.target.files]);
      e.target.value = ""; // so picking the same file again is noticed
    });
  }

  // Files can be dropped anywhere on the form; each goes to the row it fits.
  const form = $("form");
  form.addEventListener("dragover", (e) => { e.preventDefault(); form.classList.add("over"); });
  form.addEventListener("dragleave", (e) => { if (!form.contains(e.relatedTarget)) form.classList.remove("over"); });
  form.addEventListener("drop", (e) => {
    e.preventDefault();
    form.classList.remove("over");
    const files = [...e.dataTransfer.files];
    for (const kind of Object.keys(picked)) choose(kind, files, true);
  });

  function setMode(quill) {
    if (busy) return;
    quillMode = quill;
    $("mode-app").setAttribute("aria-pressed", String(!quill));
    $("mode-quill").setAttribute("aria-pressed", String(quill));
    $("quill-row").hidden = !quill;
    document.querySelector('[data-for="ipa"]').hidden = quill;
    $("sign").textContent = quill ? "Sign Quill" : "Sign App";
    $("lead").textContent = quill
      ? "Add your certificate and Quill is signed for you. No IPA to find."
      : "Sign an IPA with your own certificate, right in your browser.";
    $("privacy").lastChild.textContent = quill && canInstall
      ? " Your password stays here too. To install, the signed Quill and your profile are uploaded and removed after 10 minutes."
      : " Signing runs inside this page, with the same engine the Quill app uses (zsign).";
    $("privacy").firstChild.textContent = quill && canInstall ? "Your certificate stays on this device." : "Nothing is uploaded.";
    history.replaceState(null, "", quill ? "#quill" : location.pathname);
    reset();
  }
  $("mode-app").addEventListener("click", () => setMode(false));
  $("mode-quill").addEventListener("click", () => setMode(true));

  // More options slides open and closed.
  const more = document.querySelector(".more");
  const body = more.querySelector(".body");
  let slide = null;
  more.querySelector("summary").addEventListener("click", (e) => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    e.preventDefault();
    const opening = !more.open || more.classList.contains("closing");
    const from = more.open ? body.getBoundingClientRect().height : 0;
    if (slide) slide.cancel();
    more.open = true;
    more.classList.toggle("closing", !opening);
    const to = opening ? body.scrollHeight : 0;
    slide = body.animate(
      [{ height: `${from}px`, opacity: from ? 1 : 0 }, { height: `${to}px`, opacity: to ? 1 : 0 }],
      { duration: 300, easing: "cubic-bezier(0.22, 1, 0.36, 1)" },
    );
    slide.onfinish = () => {
      if (!opening) more.open = false;
      more.classList.remove("closing");
      slide = null;
    };
  });

  // Installing needs the server's storage; without it the page offers the download only.
  fetch("/signer-install?check").then((r) => { canInstall = r.status === 204; if (quillMode) setMode(true); }).catch(() => {});
  if (location.hash === "#quill") setMode(true);

  function finish() {
    if (worker) worker.terminate();
    worker = null;
    busy = false;
    $("bar").hidden = true;
    $("sign").disabled = false;
  }

  function explain(log) {
    if (/mac verify|PKCS12|can't load p12|private key/i.test(log)) return "The certificate could not be opened. Check the password.";
    if (/provision/i.test(log)) return "The profile does not work with this certificate. Use the pair that came together.";
    if (/unzip failed|payload/i.test(log)) return "That file is not a valid IPA.";
    if (/memory|allocation/i.test(log)) return "This app is too large for the browser. Try a computer, or sign it with Quill.";
    return "Signing failed. Check that all three files are right and try again.";
  }

  async function latestQuill() {
    if (quillFile) return quillFile;
    const response = await fetch("/quill-ipa");
    if (!response.ok) throw new Error("download");
    quillFile = new File([await response.blob()], "Quill.ipa");
    return quillFile;
  }

  // A profile for one specific app ID only fits an app that uses that ID.
  function fitQuillToProfile(options) {
    if (!profileID || profileID === "*" || options.bundleId) return;
    if (profileID.endsWith("*")) {
      options.bundleId = profileID.slice(0, -1) + "quill";
    } else {
      options.bundleId = profileID;
      options.removeExtensions = true;
    }
  }

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (busy) return;
    busy = true;
    const quill = quillMode;
    let log = "";
    if (resultURL) URL.revokeObjectURL(resultURL);
    $("result").hidden = true;
    $("sign").disabled = true;
    $("bar").hidden = false;

    const options = {};
    for (const id of ["name", "bundleId", "version"]) options[id] = $(id).value.trim();
    for (const id of ["files", "removeExtensions", "removeWatch", "removeDeviceLimit"]) options[id] = $(id).checked;
    const password = $("password").value;

    let ipa = picked.ipa[0];
    if (quill) {
      fitQuillToProfile(options);
      status("Getting the latest Quill…");
      try {
        ipa = await latestQuill();
      } catch {
        finish();
        return status("Quill could not be downloaded. Try again.", true);
      }
    }
    status("Signing. Keep this tab open.");

    worker = new Worker("/signer/worker.js");
    const fail = (message) => { finish(); status(explain(log + message), true); };
    worker.onerror = (e) => fail(e.message || "");
    worker.onmessage = ({ data }) => {
      if (data.type === "log") {
        log += data.line + "\n";
        return;
      }
      if (data.type === "error") return fail(data.message);
      finish();
      resultBlob = new Blob([data.buffer], { type: "application/octet-stream" });
      resultURL = URL.createObjectURL(resultBlob);
      const name = ipa.name.replace(/\.ipa$/i, "") + "-signed.ipa";
      const found = log.match(/AppName:.*\n>>> BundleId:\s+(\S+)\n>>> Version:\s+(\S+)/);
      meta = found && { bundle: found[1], version: found[2] };
      $("download").href = resultURL;
      $("download").download = name;
      $("result-title").textContent = quill ? "Quill is signed" : "Your app is signed";
      $("result-info").textContent = `${name} (${size(resultBlob.size)})`;
      const installable = quill && canInstall && isiOS && !!meta;
      $("install").hidden = !installable;
      $("open-install").hidden = true;
      $("install").disabled = false;
      $("install").textContent = "Install Quill";
      $("download").classList.toggle("btn-primary", !installable);
      $("download").classList.toggle("btn-secondary", installable);
      $("install-note").hidden = !quill;
      $("install-note").textContent = installable
        ? "Installing uploads this signed copy for 10 minutes. Your certificate and password are not sent."
        : canInstall ? "To install in one tap, open this page on your iPhone or iPad." : "Install the downloaded IPA with Apple Configurator, Sideloadly or another installer.";
      $("result").hidden = false;
      status("");
    };
    worker.postMessage({ ipa, p12: picked.p12[0], profiles: picked.prov, password, options });
  });

  // XMLHttpRequest, because fetch can't report how much of an upload has gone.
  function upload(url, blob, progress) {
    return new Promise((resolve, reject) => {
      const request = new XMLHttpRequest();
      request.open("POST", url);
      request.responseType = "json";
      request.upload.onprogress = (e) => { if (e.lengthComputable) progress(Math.floor((e.loaded / e.total) * 100)); };
      request.onload = () => (request.status === 200 && request.response ? resolve(request.response) : reject(new Error(String(request.status))));
      request.onerror = request.onabort = request.ontimeout = () => reject(new Error("network"));
      request.timeout = 5 * 60 * 1000;
      request.send(blob);
    });
  }

  $("install").addEventListener("click", async () => {
    const button = $("install");
    const blob = resultBlob;
    button.disabled = true;
    button.textContent = "Uploading…";
    $("install-note").textContent = `Uploading ${size(blob.size)}. Keep this page open.`;
    try {
      const { id } = await upload(`/signer-install?${new URLSearchParams(meta)}`, blob, (percent) => {
        button.textContent = percent < 100 ? `Uploading ${percent}%` : "Finishing…";
      });
      if (blob !== resultBlob) return; // signed again meanwhile
      const manifest = `${location.origin}/signer-install?id=${id}&type=plist`;
      // iOS opens the install prompt reliably only from a tap, so hand over a link to tap.
      $("open-install").href = `itms-services://?action=download-manifest&url=${encodeURIComponent(manifest)}`;
      $("open-install").hidden = false;
      button.hidden = true;
      $("install-note").textContent = "Tap Install Quill, choose Install, then check your Home Screen. The link works for 10 minutes.";
    } catch (error) {
      if (blob !== resultBlob) return;
      button.textContent = "Try again";
      button.disabled = false;
      $("install-note").textContent = error.message === "429"
        ? "Too many uploads. Try again in an hour, or download the IPA."
        : "The upload failed. Try again on a stronger connection, or download the IPA.";
    }
  });
})();
