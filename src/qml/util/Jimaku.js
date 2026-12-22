.pragma library
.import "SubMatch.js" as SubMatch

/*
 * Which Jimaku file fits a video. Pure functions, no Qt: tested with Deno
 * (tools/jimaku_test.js).
 */

/* Season in a title: "Oshi no Ko S3", "3rd Season", "Season 3", "Slave 2".
 * A bare trailing number only counts with `bare`. 0 = none. */
function seasonOf(title, bare) {
    var s = String(title || "");
    var m = s.match(/(?:^|[^A-Za-z0-9])S0*(\d{1,2})(?![A-Za-z0-9])/i) ||
            s.match(/\bSeason\s*0*(\d{1,2})\b/i) ||
            s.match(/\b(\d{1,2})(?:st|nd|rd|th)\s+Season\b/i) ||
            s.match(/第\s*(\d{1,2})\s*期/) ||
            (bare ? s.match(/\S\s+([2-9])$/) : null);
    return m ? parseInt(m[1], 10) : 0;
}

/* Season of an AniList entry ({ title, english, native }), 0 = not in its name */
function mediaSeason(media) {
    if (!media) {
        return 0;
    }
    return seasonOf(media.title, true) || seasonOf(media.english, true) || seasonOf(media.native, false);
}

/* ".ja[cc]", ".ja-jp[sdh]", ".jpn", ".ja-en" at the end of a name */
function splitTag(base) {
    var m = base.match(/\.([A-Za-z]{2,3})(?:[-_&]([A-Za-z]{2,4}))?\s*(?:\[(?:cc|sdh|forced)\])?$/i);
    var langs = { ja: 1, jp: 1, jpn: 1, en: 1, eng: 1, zh: 1, chs: 1, cht: 1, chi: 1, sc: 1, tc: 1, ko: 1, kor: 1 };
    if (!m || !langs[m[1].toLowerCase()]) {
        return { stem: base, japanese: true, tagged: false, bilingual: false };
    }
    var one = m[1].toLowerCase(), two = (m[2] || "").toLowerCase();
    function ja(x) { return x === "ja" || x === "jp" || x === "jpn"; }
    return {
        stem: base.substring(0, m.index),
        japanese: ja(one) || ja(two),
        tagged: true,
        bilingual: two.length > 0 && !(ja(one) && ja(two))
    };
}

function release(name) {
    var group = name.match(/^\s*\[([^\]]+)\]/);
    return {
        group: group ? group[1].toLowerCase() : "",
        disc: /\b(?:BD|BDRip|BDRemux|Blu-?ray|DVD|DVDRip)(?:\b|\d)/i.test(name),
        netflix: /\b(?:NF|Netflix)\b/i.test(name),
        amazon: /\b(?:AMZN|Amazon)\b/i.test(name),
        web: /\bWEB(?:-?DL|-?Rip)?\b/i.test(name)
    };
}

/* A film: no episode number to look for */
function isMovie(videoName, media) {
    return (media && media.format === "MOVIE") || SubMatch.movieTitle(videoName) !== null;
}

/* The episode to ask Jimaku for; kind "episode" | "movie" | "none" (extras) */
function episodeOf(videoName, media) {
    if (isMovie(videoName, media)) {
        return { kind: "movie", season: 0, ep: 0 };
    }
    var e = SubMatch.parseEpisode(SubMatch.splitExt(videoName).base);
    return e.kind === "episode" ? e : { kind: "none", season: 0, ep: 0 };
}

/*
 * files: Jimaku's list [{ name, url, size }].
 * Returns { files: usable text subtitles, best first, each with `fits`,
 *           best: the file to load without asking, or null,
 *           skipped: how many files Memento can't open (zip, 7z...) }
 * The AniList entry decides the season, not the folder or the file name.
 */
function rank(files, videoName, media) {
    var video = episodeOf(videoName, media);
    var from = release(videoName);
    var titleSeason = mediaSeason(media);
    var skipped = 0;
    var rows = [];
    var seasons = {};

    files.forEach(function (f) {
        var parts = SubMatch.splitExt(f.name);
        if ([".srt", ".ass", ".ssa", ".vtt"].indexOf(parts.ext) < 0) {
            ++skipped;
            return;
        }
        var tag = splitTag(parts.base);
        var e = SubMatch.parseEpisode(tag.stem);
        var season = e.season || seasonOf(tag.stem, false);
        var epFits = video.kind === "movie" ||
            (video.kind === "episode" && e.kind === "episode" && e.ep === video.ep);
        if (epFits && season > 0) {
            seasons[season] = true;
        }
        rows.push({ file: f, ext: parts.ext, tag: tag, season: season, epFits: epFits });
    });

    /* One entry with several seasons in it (FMA: Netflix's S01-S05): only
     * the wanted one fits. All files agree on a season: it's the entry's. */
    var several = Object.keys(seasons).length > 1;
    var want = titleSeason;
    if (!want && video.season > 0) {
        want = video.season;
    }
    if (!want) {
        want = 1;
    }
    /* "S02E03" on an entry whose name has no season: maybe season 1's entry */
    var doubtful = !titleSeason && video.season > 1;

    rows.forEach(function (r) {
        r.fits = r.epFits && r.tag.japanese && !(several && r.season > 0 && r.season !== want);
        r.sure = r.fits && (!doubtful || r.season === video.season);
        var to = release(r.file.name);
        var score = r.fits ? 1000 : (r.epFits ? 100 : 0);
        if (doubtful && r.sure) { score += 200; }
        if (from.group.length > 0 && from.group === to.group) { score += 50; }
        if (from.disc && to.disc) { score += 20; }
        if ((from.netflix && to.netflix) || (from.amazon && to.amazon)) { score += 30; }
        if (from.web && !from.disc && (to.web || to.netflix || to.amazon)) { score += 10; }
        if (r.tag.bilingual) { score -= 15; }
        if (!r.tag.japanese) { score -= 500; }
        if (r.tag.tagged) { score += 2; }
        if (r.ext === ".srt") { score += 3; }
        r.score = score;
    });
    rows.sort(function (a, b) {
        return b.score - a.score || a.file.name.localeCompare(b.file.name, undefined, { numeric: true });
    });

    var out = rows.map(function (r) {
        return { name: r.file.name, url: r.file.url, size: r.file.size, ext: r.ext, fits: r.fits, sure: r.sure };
    });
    return { files: out, best: out.length > 0 && out[0].sure ? out[0] : null, skipped: skipped };
}

/* File name to save as, next to the video: "<video>.ja.srt" */
function saveName(videoName, ext, suffix) {
    return SubMatch.splitExt(videoName).base + (suffix || "") + ".ja" + ext;
}
