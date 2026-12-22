// Run: deno run --allow-read tools/jimaku_test.js
// jimaku_data.json = real answers of Jimaku's API (22 Dec 2026), by AniList id
const read = (p) => Deno.readTextFileSync(new URL(p, import.meta.url));
const sub = new Function(read("../src/qml/util/SubMatch.js").replace(".pragma library", "") +
  "; return { splitExt, parseEpisode, movieTitle };")();
const J = new Function("SubMatch", read("../src/qml/util/Jimaku.js").replace(".pragma library", "")
  .replace(/^\.import.*$/m, "") + "; return { rank, seasonOf, mediaSeason, splitTag, saveName, episodeOf };")(sub);
const data = JSON.parse(read("./jimaku_data.json"));

let fails = 0, n = 0;
function eq(label, got, want) {
  ++n;
  const g = JSON.stringify(got), w = JSON.stringify(want);
  if (g !== w) { fails++; console.log("FAIL", label, "\n  got ", g, "\n  want", w); }
}
const best = (id, video, media) => J.rank(data[id], video, media).best?.name ?? null;

eq("season S3", J.seasonOf("Oshi no Ko S3"), 3);
eq("season 3rd", J.seasonOf("[Oshi no Ko] 3rd Season"), 3);
eq("season 2 bare", J.mediaSeason({ title: "Mato Seihei no Slave 2" }), 2);
eq("season none", J.mediaSeason({ title: "Mob Psycho 100", english: "Mob Psycho 100" }), 0);
eq("tag cc", J.splitTag("x.WEBRip.Netflix.ja[cc]").stem, "x.WEBRip.Netflix");
eq("tag sdh", J.splitTag("x.ja-jp[sdh]").bilingual, false);
eq("tag ja-en", J.splitTag("x.ja-en").bilingual, true);
eq("tag en", J.splitTag("x.en").japanese, false);
eq("save name", J.saveName("Show - 01 (BD).mkv", ".ass"), "Show - 01 (BD).ja.ass");

// FMA:B, one entry holding Netflix's five "seasons"
const fma = { title: "Hagane no Renkinjutsushi: FULLMETAL ALCHEMIST", english: "Fullmetal Alchemist: Brotherhood", format: "TV" };
const fmaVideo = "[VCB-Studio] Fullmetal Alchemist꞉ Brotherhood [01][Ma10p_1080p][x265_flac].mkv";
const r = J.rank(data["5114"], fmaVideo, fma);
eq("fma: seasons 2-5 don't fit", r.files.filter(f => f.fits && /S0[2-5]E/.test(f.name)).length, 0);
eq("fma: all still listed", r.files.length, 8);
eq("fma: sure pick", r.best !== null && !/S0[2-5]E/.test(r.best.name), true);
eq("fma: S02E01 video", best("5114", "Fullmetal Alchemist S02E01.mkv", fma).includes("S02E01"), true);

// Folder and files say S01, AniList says season 3: AniList is right
const oshi = { title: "[Oshi no Ko] 3rd Season", english: "OSHI NO KO Season 3", format: "TV" };
eq("oshi s01 name", best("182587", "Oshi no Ko S01E01 [BDRip].mkv", oshi) !== null, true);
eq("oshi all fit", J.rank(data["182587"], "Oshi no Ko - 01.mkv", oshi).files.every(f => f.fits), true);

eq("slave s2", best("176276", "Mato Seihei no Slave S02E03.mkv", { title: "Mato Seihei no Slave 2" })?.includes("S02E03"), true);
eq("yaiba same group", best("177476", "[NanakoRaws] Shin Samurai-den Yaiba - 02 (NTV 1920x1080 x265 AAC).mkv",
  { title: "Shin Samurai-den YAIBA" }), "[NanakoRaws] Shin Samurai-den Yaiba - 02 (NTV 1920x1080 x265 AAC).srt");
eq("yaiba netflix", best("177476", "Yaiba S01E02 1080p NF WEB-DL.mkv", { title: "Shin Samurai-den YAIBA" })?.includes("Netflix") ||
  best("177476", "Yaiba S01E02 1080p NF WEB-DL.mkv", { title: "Shin Samurai-den YAIBA" })?.includes(" NF "), true);
eq("precure", best("157883", "[Moozzi2] Hirogaru Sky! Precure - 05 (BD 1920x1080).mkv", { title: "Hirogaru Sky! Precure" }) !== null, true);
eq("illya bd", best("14829", "[Reinforce] Fate／kaleid liner Prisma Illya - 01 (BDRip 1920x1080 x264 FLAC).mkv",
  { title: "Fate/kaleid liner Prisma Illya", format: "ONA" }), "[loligeddon] Fate Kaleid Liner Prisma Illya - 01v2 [BD1080p][B60B8D4A].srt");
const broly = J.rank(data["101302"], "Dragon.Ball.Super.Broly.2018.BluRay.1080p.mkv", { title: "Dragon Ball Super: Broly", format: "MOVIE" });
eq("movie", broly.best !== null, true);
eq("movie: 7z left out", [broly.files.length, broly.skipped], [3, 1]);

// No guessing
eq("wrong episode", best("177476", "Yaiba - 09.mkv", { title: "Shin Samurai-den YAIBA" }), null);
eq("extras", best("177476", "Yaiba - NCOP1.mkv", { title: "Shin Samurai-den YAIBA" }), null);
eq("S02 on a season-less entry", best("177476", "Yaiba S02E02.mkv", { title: "Shin Samurai-den YAIBA" }), null);
eq("english only", J.rank([{ name: "Show - 01.en.srt" }], "Show - 01.mkv", {}).best, null);
eq("empty", J.rank([], "Show - 01.mkv", {}).best, null);

console.log(fails === 0 ? `all ${n} passed` : `${fails} of ${n} FAILED`);
if (fails) Deno.exit(1);
