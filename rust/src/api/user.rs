use std::sync::{Mutex, MutexGuard, OnceLock};

use anyhow::{anyhow, Result};
use flutter_rust_bridge::frb;
use rusqlite::Connection;

use crate::db::user;

/// A word saved in history or bookmarks (display fields only).
pub struct SavedWord {
    pub kanji: String,
    pub reading: String,
    pub meanings: Vec<String>,
    pub pos: Vec<String>,
}

static USER_DB: OnceLock<Mutex<Connection>> = OnceLock::new();

/// Opens (creating if needed) `user_data.db`. Safe to call more than once.
pub fn init_user_data(path: String) -> Result<()> {
    if USER_DB.get().is_none() {
        let _ = USER_DB.set(Mutex::new(user::open(&path)?));
    }
    Ok(())
}

fn conn() -> Result<MutexGuard<'static, Connection>> {
    USER_DB
        .get()
        .ok_or_else(|| anyhow!("user data not initialized"))?
        .lock()
        .map_err(|_| anyhow!("user data lock poisoned"))
}

#[frb(sync)]
pub fn add_history(word: SavedWord) -> Result<()> {
    user::add_history(&*conn()?, &word)
}

#[frb(sync)]
pub fn list_history() -> Result<Vec<SavedWord>> {
    user::list(&*conn()?, "history")
}

#[frb(sync)]
pub fn set_bookmark(word: SavedWord, bookmarked: bool) -> Result<()> {
    user::set_bookmark(&*conn()?, &word, bookmarked)
}

#[frb(sync)]
pub fn is_bookmarked(kanji: String, reading: String) -> Result<bool> {
    user::is_bookmarked(&*conn()?, &kanji, &reading)
}

#[frb(sync)]
pub fn list_bookmarks() -> Result<Vec<SavedWord>> {
    user::list(&*conn()?, "bookmarks")
}

/// Anki-ready CSV of all bookmarks; Dart writes it to a file and shares it.
#[frb(sync)]
pub fn bookmarks_csv() -> Result<String> {
    user::bookmarks_csv(&*conn()?)
}
