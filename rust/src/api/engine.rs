use std::sync::{Mutex, OnceLock};

use anyhow::{anyhow, Result};
use flutter_rust_bridge::frb;
use lindera_tokenizer::tokenizer::Tokenizer;
use rusqlite::Connection;

use crate::core::deconjugate::group;
use crate::core::tokenizer::{build_tokenizer, normalize_for_lookup, tokenize};
use crate::db;

/// One lookup unit returned to Dart. Offsets are char (Unicode scalar) indices into the input.
pub struct WordEntry {
    pub surface: String,
    pub lemma: String,
    pub kanji: String,
    pub reading: String,
    pub meanings: Vec<String>,
    /// JMdict part-of-speech codes, e.g. `["v5u", "vt"]`.
    pub pos: Vec<String>,
    pub char_start: u32,
    pub char_end: u32,
    pub found: bool,
}

static TOKENIZER: OnceLock<Tokenizer> = OnceLock::new();
static DB_CONN: OnceLock<Mutex<Connection>> = OnceLock::new();

#[frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// Loads the IPADIC tokenizer and opens the dictionary read-only. Safe to call more than once.
pub fn init_engine(db_path: String) -> Result<()> {
    if TOKENIZER.get().is_none() {
        let _ = TOKENIZER.set(build_tokenizer()?);
    }
    if DB_CONN.get().is_none() {
        let _ = DB_CONN.set(Mutex::new(db::open_readonly(&db_path)?));
    }
    Ok(())
}

#[frb(sync)]
pub fn analyze_text(text: String) -> Result<Vec<WordEntry>> {
    let tokenizer = TOKENIZER
        .get()
        .ok_or_else(|| anyhow!("engine not initialized"))?;
    let conn_lock = DB_CONN
        .get()
        .ok_or_else(|| anyhow!("engine not initialized"))?;

    // NLP work happens before taking the DB lock.
    let groups = group(tokenize(tokenizer, &text)?);

    let conn = conn_lock
        .lock()
        .map_err(|_| anyhow!("dictionary lock poisoned"))?;

    let mut out = Vec::with_capacity(groups.len());
    for g in groups {
        let lemma_key = normalize_for_lookup(&g.lemma);
        let hit = match db::lookup(&conn, &lemma_key)? {
            Some(e) => Some(e),
            None => db::lookup(&conn, &normalize_for_lookup(&g.surface))?,
        };
        let found = hit.is_some();
        let e = hit.unwrap_or(db::DbEntry {
            kanji: String::new(),
            reading: String::new(),
            meanings: Vec::new(),
            pos: Vec::new(),
        });
        out.push(WordEntry {
            surface: g.surface,
            lemma: g.lemma,
            kanji: e.kanji,
            reading: e.reading,
            meanings: e.meanings,
            pos: e.pos,
            char_start: g.char_start as u32,
            char_end: g.char_end as u32,
            found,
        });
    }
    Ok(out)
}

/// KANJIDIC2 breakdown for one character.
pub struct KanjiEntry {
    pub kanji: String,
    pub strokes: u32,
    pub meanings: Vec<String>,
    pub onyomi: Vec<String>,
    pub kunyomi: Vec<String>,
}

/// One entry per distinct character of `text` found in KANJIDIC2, in input order
/// (kana and punctuation are simply not found).
#[frb(sync)]
pub fn lookup_kanji(text: String) -> Result<Vec<KanjiEntry>> {
    let conn = DB_CONN
        .get()
        .ok_or_else(|| anyhow!("engine not initialized"))?
        .lock()
        .map_err(|_| anyhow!("dictionary lock poisoned"))?;
    let mut seen = Vec::new();
    let mut out = Vec::new();
    for ch in text.chars() {
        if seen.contains(&ch) {
            continue;
        }
        seen.push(ch);
        if let Some(k) = db::kanji(&conn, ch.encode_utf8(&mut [0; 4]))? {
            out.push(KanjiEntry {
                kanji: k.kanji,
                strokes: k.strokes,
                meanings: k.meanings,
                onyomi: k.onyomi,
                kunyomi: k.kunyomi,
            });
        }
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;

    fn init() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../assets/dictionary.db");
        init_engine(path.to_string()).expect("init_engine");
    }

    #[test]
    fn end_to_end_lookup() {
        init();
        let r = analyze_text("使っていない".into()).expect("analyze");
        assert_eq!(r.len(), 1);
        assert_eq!(r[0].lemma, "使う");
        assert_eq!(r[0].reading, "つかう");
        assert!(r[0].found);
    }

    #[test]
    fn kanji_breakdown() {
        init();
        let r = lookup_kanji("日本語を日".into()).expect("lookup_kanji");
        let chars: Vec<_> = r.iter().map(|k| k.kanji.as_str()).collect();
        assert_eq!(chars, ["日", "本", "語"]);
        assert_eq!(r[0].strokes, 4);
    }

    #[test]
    #[cfg_attr(debug_assertions, ignore)]
    fn kanji_latency_under_10ms() {
        init();
        let text = "日本語能力試験";
        lookup_kanji(text.into()).expect("warm-up");
        let runs = 100;
        let start = Instant::now();
        for _ in 0..runs {
            lookup_kanji(text.into()).expect("lookup_kanji");
        }
        let avg = start.elapsed() / runs;
        println!("avg lookup_kanji latency: {avg:?}");
        assert!(avg.as_millis() < 10, "avg latency {avg:?} exceeds 10 ms");
    }

    // Debug builds of lindera are not representative; run with `cargo test --release`.
    #[test]
    #[cfg_attr(debug_assertions, ignore)]
    fn latency_under_10ms() {
        init();
        let text = "日本語の本を読んでいない";
        analyze_text(text.into()).expect("warm-up");
        let runs = 100;
        let start = Instant::now();
        for _ in 0..runs {
            analyze_text(text.into()).expect("analyze");
        }
        let avg = start.elapsed() / runs;
        println!("avg analyze_text latency: {avg:?}");
        assert!(avg.as_millis() < 10, "avg latency {avg:?} exceeds 10 ms");
    }
}
