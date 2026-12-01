pub mod user;

use anyhow::{Context, Result};
use rusqlite::{Connection, OpenFlags, OptionalExtension};

pub struct DbEntry {
    pub kanji: String,
    pub reading: String,
    pub meanings: Vec<String>,
    pub pos: Vec<String>,
}

pub struct KanjiRow {
    pub kanji: String,
    pub strokes: u32,
    pub meanings: Vec<String>,
    pub onyomi: Vec<String>,
    pub kunyomi: Vec<String>,
}

pub fn open_readonly(path: &str) -> Result<Connection> {
    Connection::open_with_flags(
        path,
        OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX,
    )
    .with_context(|| format!("cannot open dictionary at {path}"))
}

fn json_list(s: Option<String>) -> Vec<String> {
    s.and_then(|s| serde_json::from_str(&s).ok())
        .unwrap_or_default()
}

/// Best match for `term`. Ordering is deterministic:
/// entry whose headword kanji equals the term → higher ke_pri/re_pri priority
/// → kanji-form hit → lowest ent_seq.
pub fn lookup(conn: &Connection, term: &str) -> Result<Option<DbEntry>> {
    let mut stmt = conn.prepare_cached(
        "SELECT w.kanji, w.reading, w.meanings, w.pos
           FROM jmdict_lookup l JOIN jmdict_word w ON w.ent_seq = l.ent_seq
          WHERE l.term = ?1
          ORDER BY (w.kanji = ?1) DESC, w.priority DESC, l.is_kanji DESC, CAST(w.ent_seq AS INTEGER)
          LIMIT 1",
    )?;
    Ok(stmt
        .query_row([term], |r| {
            Ok(DbEntry {
                kanji: r.get::<_, Option<String>>(0)?.unwrap_or_default(),
                reading: r.get::<_, Option<String>>(1)?.unwrap_or_default(),
                meanings: json_list(r.get(2)?),
                pos: json_list(r.get(3)?),
            })
        })
        .optional()?)
}

/// KANJIDIC2 row for one character (PK lookup).
pub fn kanji(conn: &Connection, ch: &str) -> Result<Option<KanjiRow>> {
    let mut stmt = conn.prepare_cached(
        "SELECT kanji, strokes, meaning, onyomi, kunyomi FROM kanjidic WHERE kanji = ?1",
    )?;
    Ok(stmt
        .query_row([ch], |r| {
            Ok(KanjiRow {
                kanji: r.get(0)?,
                strokes: r.get::<_, Option<u32>>(1)?.unwrap_or_default(),
                meanings: json_list(r.get(2)?),
                onyomi: json_list(r.get(3)?),
                kunyomi: json_list(r.get(4)?),
            })
        })
        .optional()?)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dict() -> Result<Connection> {
        open_readonly(concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../assets/dictionary.db"
        ))
    }

    #[test]
    fn priority_beats_lower_ent_seq() -> Result<()> {
        let conn = dict()?;
        // Without priority these resolve to rare 飴 / 佳味 (lower ent_seq).
        let first =
            |t| -> Result<String> { Ok(lookup(&conn, t)?.map(|e| e.kanji).unwrap_or_default()) };
        assert_eq!(first("あめ")?, "雨");
        assert_eq!(first("かみ")?, "紙");
        Ok(())
    }

    #[test]
    fn lookup_returns_pos() -> Result<()> {
        let e = lookup(&dict()?, "使う")?.context("使う missing")?;
        assert_eq!(e.pos, ["v5u", "vt"]);
        Ok(())
    }

    #[test]
    fn kanjidic_row() -> Result<()> {
        let conn = dict()?;
        let k = kanji(&conn, "日")?.context("日 missing")?;
        assert_eq!(k.strokes, 4);
        assert!(k.onyomi.contains(&"ニチ".to_string()));
        assert!(k.meanings.contains(&"day".to_string()));
        assert!(kanji(&conn, "を")?.is_none());
        Ok(())
    }
}
