export interface WebImage {
  url: string;
  thumbUrl: string;
  title: string;
  author: string;
  license: string;
}

export const USER_AGENT = "OhMyEnglish/0.1 (educational, non-commercial)";
const ENDPOINT = "https://commons.wikimedia.org/w/api.php";
const ALLOWED_EXT = new Set(["jpg", "jpeg", "png", "gif", "webp"]);
const MAX_RESULTS = 5;

interface MetaValue {
  value?: unknown;
}
interface ImageInfo {
  url?: unknown;
  thumburl?: unknown;
  extmetadata?: { Artist?: MetaValue; LicenseShortName?: MetaValue };
}
interface Page {
  index?: number;
  title?: string;
  imageinfo?: ImageInfo[];
}

const ENTITIES: Record<string, string> = { "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": '"', "&#39;": "'", "&nbsp;": " " };

/** Decodifica entidades (uma passada só), depois remove tags e qualquer `<`/`>` que sobrar. */
function stripHtml(html: string): string {
  return html
    .replace(/&(?:amp|lt|gt|quot|#39|nbsp);/g, (m) => ENTITIES[m] ?? m)
    .replace(/<[^>]*>/g, "")
    .replace(/[<>]/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

function extOf(url: string): string {
  try {
    const p = new URL(url).pathname;
    return p.slice(p.lastIndexOf(".") + 1).toLowerCase();
  } catch {
    return "";
  }
}

// upload.wikimedia.org serve os originais; thumb.wikimedia.org serve as miniaturas devolvidas pela API.
const ALLOWED_HOSTS = new Set(["upload.wikimedia.org", "thumb.wikimedia.org"]);

function isWikimediaUrl(u: unknown): u is string {
  if (typeof u !== "string") return false;
  try {
    const url = new URL(u);
    return url.protocol === "https:" && ALLOWED_HOSTS.has(url.hostname);
  } catch {
    return false;
  }
}

export class WikimediaHttpError extends Error {
  constructor(
    readonly status: number,
    readonly retryAfter: string | null,
  ) {
    super(`wikimedia HTTP ${status}`);
    this.name = "WikimediaHttpError";
  }
}

const BUSY_CODES = new Set(["cirrussearch-too-busy-error", "ratelimited", "maxlag"]);
const BUSY_RETRY_SECONDS = "15";

export async function searchWikimedia(q: string, fetchImpl: typeof fetch): Promise<WebImage[]> {
  const params = new URLSearchParams({
    action: "query",
    format: "json",
    generator: "search",
    gsrnamespace: "6",
    gsrsearch: `filetype:bitmap ${q}`,
    gsrlimit: "6",
    prop: "imageinfo",
    iiprop: "url|extmetadata",
    iiurlwidth: "640",
  });
  const res = await fetchImpl(`${ENDPOINT}?${params.toString()}`, {
    headers: { "User-Agent": USER_AGENT, Accept: "application/json" },
    signal: AbortSignal.timeout(5000),
  });
  if (!res.ok) throw new WikimediaHttpError(res.status, res.headers.get("retry-after"));
  const data = (await res.json()) as { error?: unknown; query?: { pages?: Record<string, Page> } };
  // Sobrecarga também chega como erro dentro de um 200: vale a mesma pausa de um 503, só que curta.
  const code = (data.error as { code?: unknown } | undefined)?.code;
  if (typeof code === "string" && BUSY_CODES.has(code)) throw new WikimediaHttpError(503, BUSY_RETRY_SECONDS);
  if (data.error) throw new Error(`wikimedia API error: ${JSON.stringify(data.error).slice(0, 200)}`);
  // Sem `query` = busca sem resultados (resposta legítima): lista vazia.
  const pages = Object.values(data.query?.pages ?? {}).sort((a, b) => (a.index ?? 0) - (b.index ?? 0));

  const out: WebImage[] = [];
  for (const page of pages) {
    const info = page.imageinfo?.[0];
    if (!info || !isWikimediaUrl(info.url)) continue;
    if (!ALLOWED_EXT.has(extOf(info.url))) continue; // descarta svg/tif/pdf etc.
    const thumb = isWikimediaUrl(info.thumburl) ? info.thumburl : info.url;
    const artist = info.extmetadata?.Artist?.value;
    const license = info.extmetadata?.LicenseShortName?.value;
    out.push({
      url: info.url,
      thumbUrl: thumb,
      title: (page.title ?? "").replace(/^File:/i, "").replace(/\.[A-Za-z0-9]+$/, "").replace(/_/g, " ").trim(),
      author: typeof artist === "string" ? stripHtml(artist) : "",
      license: typeof license === "string" ? stripHtml(license) : "",
    });
    if (out.length >= MAX_RESULTS) break;
  }
  return out;
}
