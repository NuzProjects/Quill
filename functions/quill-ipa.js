// The latest Quill.ipa, served from this site so /signer can read it
// (GitHub's release downloads don't allow other websites to).
const LATEST = "https://github.com/NuzProjects/Quill/releases/latest/download/Quill.ipa";

export async function onRequestGet() {
  const upstream = await fetch(LATEST, { cf: { cacheTtl: 300, cacheEverything: true } });
  if (!upstream.ok) return new Response("Could not get Quill", { status: 502, headers: { "Cache-Control": "no-store" } });
  const headers = { "Content-Type": "application/octet-stream", "Cache-Control": "public, max-age=300" };
  const length = upstream.headers.get("Content-Length");
  if (length) headers["Content-Length"] = length;
  return new Response(upstream.body, { headers });
}
