use anyhow::{anyhow, Result};
use lindera_core::mode::Mode;
use lindera_dictionary::{DictionaryConfig, DictionaryKind};
use lindera_tokenizer::tokenizer::{Tokenizer, TokenizerConfig};

/// One IPADIC morpheme. Offsets are in Unicode scalar values (chars) of the raw input.
#[derive(Debug, Clone)]
pub struct Morph {
    pub surface: String,
    pub lemma: String,
    pub pos: String,
    pub sub_pos: String,
    pub char_start: usize,
    pub char_end: usize,
}

pub fn build_tokenizer() -> Result<Tokenizer> {
    let config = TokenizerConfig {
        dictionary: DictionaryConfig {
            kind: Some(DictionaryKind::IPADIC),
            path: None,
        },
        user_dictionary: None,
        mode: Mode::Normal,
    };
    Tokenizer::from_config(config).map_err(|e| anyhow!("tokenizer init failed: {e}"))
}

pub fn tokenize(tokenizer: &Tokenizer, text: &str) -> Result<Vec<Morph>> {
    let mut tokens = tokenizer
        .tokenize(text)
        .map_err(|e| anyhow!("tokenize failed: {e}"))?;

    let mut out = Vec::with_capacity(tokens.len());
    let mut char_pos = 0;
    for token in tokens.iter_mut() {
        let surface = token.text;
        let char_len = surface.chars().count();
        let details = token.get_details().unwrap_or_default();
        let field = |i: usize| details.get(i).copied().filter(|v| *v != "*");

        out.push(Morph {
            surface: surface.to_string(),
            lemma: field(6).unwrap_or(surface).to_string(),
            pos: field(0).unwrap_or("").to_string(),
            sub_pos: field(1).unwrap_or("").to_string(),
            char_start: char_pos,
            char_end: char_pos + char_len,
        });
        char_pos += char_len;
    }
    Ok(out)
}

/// Lookup-key normalization: full-width ASCII → half-width, whitespace stripped.
/// Raw surface/offsets are never touched by this.
pub fn normalize_for_lookup(s: &str) -> String {
    s.chars()
        .filter(|c| !c.is_whitespace())
        .map(|c| match c {
            '\u{FF01}'..='\u{FF5E}' => char::from_u32(c as u32 - 0xFEE0).unwrap_or(c),
            _ => c,
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_full_width_and_whitespace() {
        assert_eq!(normalize_for_lookup("ＡＢＣ　１２3 漢字"), "ABC123漢字");
    }
}
