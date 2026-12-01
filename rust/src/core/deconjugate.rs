use super::tokenizer::Morph;

/// A dictionary-lookup unit: a content word plus its absorbed inflection tail.
#[derive(Debug, Clone)]
pub struct Group {
    pub surface: String,
    pub lemma: String,
    pub char_start: usize,
    pub char_end: usize,
}

fn is_inflectable_stem(m: &Morph) -> bool {
    matches!(m.pos.as_str(), "動詞" | "形容詞")
}

/// Tokens that belong to the preceding verb/adjective rather than standing alone:
/// 食べ|て|い|ない, 食べ|られ|なかっ|た, 使っ|て|しまう ...
fn is_inflection_tail(m: &Morph) -> bool {
    match m.pos.as_str() {
        "助動詞" => true,
        "動詞" => matches!(m.sub_pos.as_str(), "非自立" | "接尾"),
        "形容詞" => m.sub_pos == "非自立",
        "助詞" => m.sub_pos == "接続助詞" && matches!(m.surface.as_str(), "て" | "で"),
        _ => false,
    }
}

fn is_noise(m: &Morph) -> bool {
    matches!(m.pos.as_str(), "助詞" | "記号")
}

pub fn group(morphs: Vec<Morph>) -> Vec<Group> {
    let mut out: Vec<Group> = Vec::with_capacity(morphs.len());
    let mut open = false; // last group is an inflectable stem still accepting tails

    for m in morphs {
        if open && is_inflection_tail(&m) {
            if let Some(last) = out.last_mut() {
                last.surface.push_str(&m.surface);
                last.char_end = m.char_end;
                continue;
            }
        }
        if is_noise(&m) {
            open = false;
            continue;
        }
        open = is_inflectable_stem(&m);
        out.push(Group {
            surface: m.surface,
            lemma: m.lemma,
            char_start: m.char_start,
            char_end: m.char_end,
        });
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::core::tokenizer::{build_tokenizer, tokenize};

    fn groups(text: &str) -> Vec<(String, String)> {
        let t = build_tokenizer().expect("tokenizer");
        group(tokenize(&t, text).expect("tokenize"))
            .into_iter()
            .map(|g| (g.surface, g.lemma))
            .collect()
    }

    #[test]
    fn deconjugates_te_inai() {
        assert_eq!(
            groups("使っていない"),
            vec![("使っていない".into(), "使う".into())]
        );
    }

    #[test]
    fn deconjugates_te_iru() {
        assert_eq!(
            groups("食べている"),
            vec![("食べている".into(), "食べる".into())]
        );
    }

    #[test]
    fn deconjugates_passive_past_negative() {
        assert_eq!(
            groups("食べられなかった"),
            vec![("食べられなかった".into(), "食べる".into())]
        );
    }

    #[test]
    fn drops_particles_and_keeps_offsets() {
        let t = build_tokenizer().expect("tokenizer");
        let g = group(tokenize(&t, "本を読んでいない。").expect("tokenize"));
        let lemmas: Vec<_> = g.iter().map(|g| g.lemma.as_str()).collect();
        assert_eq!(lemmas, vec!["本", "読む"]);
        assert_eq!((g[1].char_start, g[1].char_end), (2, 8));
    }
}
