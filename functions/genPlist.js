// Install manifest for Semi Local installs: /genPlist?bundleid=&name=&version=&fetchurl=

const escapeXML = (value) =>
  String(value).replace(/[<>&'"]/g, (c) => ({ "<": "&lt;", ">": "&gt;", "&": "&amp;", "'": "&apos;", '"': "&quot;" })[c]);

// Addresses only the device or its own network can reach. 192.0.0.x is what IPv6-only Wi-Fi gives out.
const isPrivate = ([a, b, c]) =>
  a === 10 || a === 127 || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || (a === 192 && b === 0 && c === 0) ||
  (a === 169 && b === 254) || (a === 100 && b >= 64 && b <= 127) || (a === 198 && (b === 18 || b === 19));

// The device's own addresses only (Quill serves IPAs from the device), never domain names. Some Wi-Fi
// networks hand out public addresses, so one near the caller's own is allowed too.
function isLocalPayload(raw, caller) {
  let url;
  try {
    url = new URL(raw);
  } catch {
    return false;
  }
  if (url.protocol !== "http:" && url.protocol !== "https:") return false;
  if (!/\.ipa$/i.test(url.pathname)) return false;
  const host = url.hostname;
  if (host === "localhost" || host === "local.quill.madebynuz.dev" || host === "local.feather.madebynuz.dev") return true;
  const parts = host.split(".");
  if (parts.length !== 4 || !parts.every((part) => /^\d{1,3}$/.test(part) && Number(part) <= 255)) return false;
  const [a, b] = parts.map(Number);
  const near = (caller || "").split(".").map(Number);
  return isPrivate(parts.map(Number)) || (near.length === 4 && near[0] === a && near[1] === b);
}

export function onRequestGet({ request }) {
  const params = new URL(request.url).searchParams;
  const bundleID = params.get("bundleid") || "";
  const name = params.get("name") || "App";
  const version = params.get("version") || "1.0";
  const fetchURL = params.get("fetchurl") || "";

  if (!bundleID || bundleID.length > 255 || name.length > 255 || version.length > 64 || !isLocalPayload(fetchURL, request.headers.get("CF-Connecting-IP"))) {
    return new Response("Bad request", { status: 400, headers: { "Cache-Control": "no-store" } });
  }

  const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>items</key>
  <array>
    <dict>
      <key>assets</key>
      <array>
        <dict>
          <key>kind</key>
          <string>software-package</string>
          <key>url</key>
          <string>${escapeXML(fetchURL)}</string>
        </dict>
      </array>
      <key>metadata</key>
      <dict>
        <key>bundle-identifier</key>
        <string>${escapeXML(bundleID)}</string>
        <key>bundle-version</key>
        <string>${escapeXML(version)}</string>
        <key>kind</key>
        <string>software</string>
        <key>title</key>
        <string>${escapeXML(name)}</string>
      </dict>
    </dict>
  </array>
</dict>
</plist>
`;
  return new Response(plist, {
    headers: {
      "Content-Type": "application/xml; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Robots-Tag": "noindex",
    },
  });
}
