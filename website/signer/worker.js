// Runs zsign (WebAssembly) off the main thread. Everything stays in this browser tab.
importScripts("zsign.js");

onmessage = async ({ data }) => {
  const { ipa, p12, profiles, password, options } = data;
  const log = (line) => postMessage({ type: "log", line: line.replace(/\x1b\[[0-9;]*m/g, "") });
  try {
    const z = await createZsign({ print: log, printErr: log, locateFile: (f) => f });
    const FS = z.FS;
    FS.mkdir("/in");
    FS.mkdir("/out");
    // WORKERFS reads the picked files straight from disk instead of copying them into memory.
    const blobs = [{ name: "app.ipa", data: ipa }, { name: "cert.p12", data: p12 }]
      .concat(profiles.map((p, i) => ({ name: `profile${i}.mobileprovision`, data: p })));
    FS.mount(z.WORKERFS, { blobs }, "/in");

    const args = ["-k", "/in/cert.p12", "-p", password, "-z", "3", "-o", "/out/signed.ipa"];
    // Given twice, a single profile is also embedded in the app's extensions.
    const paths = profiles.map((_, i) => `/in/profile${i}.mobileprovision`);
    (paths.length === 1 ? [paths[0], paths[0]] : paths).forEach((path) => args.push("-m", path));
    // In this zsign fork -R means "embed the profile" (see signer-wasm/keep-profile.patch).
    args.push("-R");
    if (options.bundleId) args.push("-b", options.bundleId);
    if (options.name) args.push("-n", options.name);
    if (options.version) args.push("-r", options.version);
    if (options.files) args.push("-S");
    if (options.removeExtensions) args.push("-E");
    if (options.removeWatch) args.push("-W");
    if (options.removeDeviceLimit) args.push("-U");
    args.push("/in/app.ipa");

    const code = z.callMain(args);
    if (code !== 0) throw new Error("zsign failed");
    const signed = FS.readFile("/out/signed.ipa");
    postMessage({ type: "done", buffer: signed.buffer }, [signed.buffer]);
  } catch (error) {
    postMessage({ type: "error", message: String((error && error.message) || error) });
  }
};
