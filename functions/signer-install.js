// Lets /signer install the Quill it just signed. iOS only installs from an https address,
// so the signed IPA is held in the INSTALLS KV namespace for ten minutes. The certificate
// and its password are never sent here. Without the namespace, /signer offers downloads only.
const TTL = 600;
const MAX_BYTES = 25 * 1024 * 1024; // the largest value KV stores
const PER_HOUR = 10; // uploads from one address

// Counts this address's uploads in the current hour. The count can't be read back through
// GET below, which only serves upload IDs.
async function overLimit(request, kv) {
  const key = `uploads:${request.headers.get("CF-Connecting-IP") || "unknown"}:${Math.floor(Date.now() / 3600000)}`;
  const count = Number(await kv.get(key)) || 0;
  if (count >= PER_HOUR) return true;
  await kv.put(key, String(count + 1), { expirationTtl: 3600 });
  return false;
}

const reply = (body, status, headers) => new Response(body, { status, headers: { "Cache-Control": "no-store", ...headers } });
const escapeXML = (value) =>
  String(value).replace(/[<>&'"]/g, (c) => ({ "<": "&lt;", ">": "&gt;", "&": "&amp;", "'": "&apos;", '"': "&quot;" })[c]);

export async function onRequestPost({ request, env }) {
  if (!env.INSTALLS) return reply("Installing is not set up", 404);
  const url = new URL(request.url);
  if (request.headers.get("Origin") !== url.origin) return reply("Forbidden", 403);
  if (Number(request.headers.get("Content-Length")) > MAX_BYTES) return reply("Too large", 413);

  const bundle = url.searchParams.get("bundle") || "";
  const version = url.searchParams.get("version") || "1.0";
  if (!/^[A-Za-z0-9.-]{1,255}$/.test(bundle) || version.length > 64) return reply("Bad request", 400);

  const body = await request.arrayBuffer();
  if (body.byteLength > MAX_BYTES) return reply("Too large", 413);
  const start = new Uint8Array(body, 0, Math.min(4, body.byteLength));
  if (start[0] !== 0x50 || start[1] !== 0x4b || start[2] !== 3 || start[3] !== 4) return reply("Not an IPA", 400);

  if (await overLimit(request, env.INSTALLS)) return reply("Too many uploads. Try again in an hour.", 429);

  const id = crypto.randomUUID();
  await env.INSTALLS.put(id, body, { expirationTtl: TTL, metadata: { bundle, version } });
  return reply(JSON.stringify({ id }), 200, { "Content-Type": "application/json" });
}

// ?check says whether installing is available; ?id=…&type=plist|ipa serves an upload.
export async function onRequestGet({ request, env }) {
  const url = new URL(request.url);
  if (!env.INSTALLS) return reply("Installing is not set up", 404);
  if (url.searchParams.has("check")) return reply(null, 204);

  const id = url.searchParams.get("id") || "";
  if (!/^[0-9a-f-]{36}$/.test(id)) return reply("Bad request", 400);
  const { value, metadata } = await env.INSTALLS.getWithMetadata(id, "stream");
  if (!value) return reply("This install link has expired", 404);

  if (url.searchParams.get("type") === "ipa") return reply(value, 200, { "Content-Type": "application/octet-stream" });
  await value.cancel();

  const ipa = `${url.origin}${url.pathname}?id=${id}&type=ipa`;
  return reply(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>items</key>
  <array>
    <dict>
      <key>assets</key>
      <array>
        <dict><key>kind</key><string>software-package</string><key>url</key><string>${escapeXML(ipa)}</string></dict>
      </array>
      <key>metadata</key>
      <dict>
        <key>bundle-identifier</key><string>${escapeXML(metadata.bundle)}</string>
        <key>bundle-version</key><string>${escapeXML(metadata.version)}</string>
        <key>kind</key><string>software</string>
        <key>title</key><string>Quill</string>
      </dict>
    </dict>
  </array>
</dict>
</plist>
`, 200, { "Content-Type": "application/xml" });
}
