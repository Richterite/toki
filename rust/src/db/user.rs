//! Read-write `user_data.db` (history + bookmarks), kept apart from the
//! read-only dictionary so a dictionary update never touches user data.
//! Words are stored by their display fields, not `ent_seq`, for the same reason.

use anyhow::{Context, Result};
use rusqlite::Connection;

use crate::api::user::SavedWord;

const HISTORY_CAP: u32 = 500;

pub fn open(path: &str) -> Result<Connection> {
    let conn =
        Connection::open(path).with_context(|| format!("cannot open user data at {path}"))?;
    // `seq` is a counter, not a clock: it orders rows even within one millisecond.
    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS history(
             kanji TEXT NOT NULL, reading TEXT NOT NULL, meanings TEXT NOT NULL,
             pos TEXT NOT NULL, seq INTEGER NOT NULL, PRIMARY KEY(kanji, reading));
         CREATE TABLE IF NOT EXISTS bookmarks(
             kanji TEXT NOT NULL, reading TEXT NOT NULL, meanings TEXT NOT NULL,
             pos TEXT NOT NULL, seq INTEGER NOT NULL, PRIMARY KEY(kanji, reading));",
    )?;
    Ok(conn)
}

fn upsert(conn: &Connection, table: &str, w: &SavedWord) -> Result<()> {
    conn.prepare_cached(&format!(
        "INSERT INTO {table}(kanji, reading, meanings, pos, seq)
         VALUES (?1, ?2, ?3, ?4, (SELECT COALESCE(MAX(seq), 0) + 1 FROM {table}))
         ON CONFLICT(kanji, reading) DO UPDATE SET
           meanings = excluded.meanings, pos = excluded.pos, seq = excluded.seq"
    ))?
    .execute((
        &w.kanji,
        &w.reading,
        serde_json::to_string(&w.meanings)?,
        serde_json::to_string(&w.pos)?,
    ))?;
    Ok(())
}

pub fn add_history(conn: &Connection, w: &SavedWord) -> Result<()> {
    upsert(conn, "history", w)?;
    conn.prepare_cached(
        "DELETE FROM history WHERE seq NOT IN (SELECT seq FROM history ORDER BY seq DESC LIMIT ?1)",
    )?
    .execute([HISTORY_CAP])?;
    Ok(())
}

pub fn set_bookmark(conn: &Connection, w: &SavedWord, on: bool) -> Result<()> {
    if on {
        upsert(conn, "bookmarks", w)
    } else {
        conn.prepare_cached("DELETE FROM bookmarks WHERE kanji = ?1 AND reading = ?2")?
            .execute((&w.kanji, &w.reading))?;
        Ok(())
    }
}

pub fn is_bookmarked(conn: &Connection, kanji: &str, reading: &str) -> Result<bool> {
    Ok(conn
        .prepare_cached("SELECT 1 FROM bookmarks WHERE kanji = ?1 AND reading = ?2")?
        .exists((kanji, reading))?)
}

/// Newest first. `table` is one of our two constants, never user input.
pub fn list(conn: &Connection, table: &str) -> Result<Vec<SavedWord>> {
    let mut stmt = conn.prepare_cached(&format!(
        "SELECT kanji, reading, meanings, pos FROM {table} ORDER BY seq DESC"
    ))?;
    let rows = stmt.query_map([], |r| {
        let json = |i| -> rusqlite::Result<Vec<String>> {
            Ok(serde_json::from_str(&r.get::<_, String>(i)?).unwrap_or_default())
        };
        Ok(SavedWord {
            kanji: r.get(0)?,
            reading: r.get(1)?,
            meanings: json(2)?,
            pos: json(3)?,
        })
    })?;
    Ok(rows.collect::<rusqlite::Result<_>>()?)
}

/// Bookmarks as an Anki-importable CSV (Anki ≥ 2.1.55 reads the `#` header lines).
pub fn bookmarks_csv(conn: &Connection) -> Result<String> {
    let mut out = String::from("#separator:comma\n#html:false\n#columns:Front,Reading,Meaning\n");
    for w in list(conn, "bookmarks")? {
        let front = if w.kanji.is_empty() { &w.reading } else { &w.kanji };
        let fields = [front.as_str(), w.reading.as_str(), &w.meanings.join("; ")];
        let line: Vec<String> = fields.iter().map(|f| csv_field(f)).collect();
        out.push_str(&line.join(","));
        out.push('\n');
    }
    Ok(out)
}

/// RFC 4180: quote when the field holds a separator, quote or newline.
fn csv_field(s: &str) -> String {
    if s.contains([',', '"', '\n', '\r']) {
        format!("\"{}\"", s.replace('"', "\"\""))
    } else {
        s.to_string()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn word(kanji: &str, reading: &str, meanings: &[&str]) -> SavedWord {
        SavedWord {
            kanji: kanji.into(),
            reading: reading.into(),
            meanings: meanings.iter().map(|s| s.to_string()).collect(),
            pos: vec!["n".into()],
        }
    }

    fn temp_db(name: &str) -> Result<Connection> {
        let path = std::env::temp_dir().join(format!("kanji_ocr_{name}_{}.db", std::process::id()));
        let _ = std::fs::remove_file(&path);
        open(path.to_str().context("temp path")?)
    }

    #[test]
    fn history_upsert_moves_to_front() -> Result<()> {
        let conn = temp_db("history")?;
        add_history(&conn, &word("雨", "あめ", &["rain"]))?;
        add_history(&conn, &word("紙", "かみ", &["paper"]))?;
        add_history(&conn, &word("雨", "あめ", &["rain"]))?;
        let kanji: Vec<_> = list(&conn, "history")?.into_iter().map(|w| w.kanji).collect();
        assert_eq!(kanji, ["雨", "紙"]);
        Ok(())
    }

    #[test]
    fn history_is_capped() -> Result<()> {
        let conn = temp_db("cap")?;
        for i in 0..HISTORY_CAP + 5 {
            add_history(&conn, &word(&i.to_string(), "", &[]))?;
        }
        assert_eq!(list(&conn, "history")?.len(), HISTORY_CAP as usize);
        Ok(())
    }

    #[test]
    fn bookmark_toggle_and_csv_quoting() -> Result<()> {
        let conn = temp_db("bookmarks")?;
        let w = word("", "ああ", &["ah, oh", "say \"hi\""]);
        set_bookmark(&conn, &w, true)?;
        assert!(is_bookmarked(&conn, "", "ああ")?);
        let csv = bookmarks_csv(&conn)?;
        assert!(csv.ends_with("ああ,ああ,\"ah, oh; say \"\"hi\"\"\"\n"), "{csv}");
        set_bookmark(&conn, &w, false)?;
        assert!(!is_bookmarked(&conn, "", "ああ")?);
        Ok(())
    }
}
