//! Spelling, by the rules of Nepal Academy as written down in Varnavinyas.

use varnavinyas_parikshak::{
    CheckOptions, DiagnosticKind, OrthographyMode, PunctuationMode, check_text_with_options,
};

/// A wrong spelling. `start` and `end` count UTF-16 units, as Kotlin and Swift text fields do.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Fix {
    pub start: u32,
    pub end: u32,
    pub wrong: String,
    pub right: String,
    /// Why, in Nepali.
    pub reason: String,
}

/// Only clear mistakes in words. Spellings that people may choose between are left alone.
pub fn check(text: &str) -> Vec<Fix> {
    let options = CheckOptions {
        grammar: false,
        orthography_mode: OrthographyMode::CommonEditorial,
        punctuation_mode: PunctuationMode::NormalizedEditorial,
        include_noop_heuristics: false,
    };
    let units = |to: usize| text[..to].encode_utf16().count() as u32;
    check_text_with_options(text, options)
        .into_iter()
        .filter(|found| found.kind == DiagnosticKind::Error && found.incorrect != found.correction)
        .filter(|found| found.incorrect.chars().any(crate::words::is_nepali_letter))
        // तिमी जान्छौ and हामी जान्छौँ are both right.
        .filter(|found| !is_we(&found.incorrect, &found.correction) || text[..found.span.0].contains("हाम"))
        .map(|found| Fix {
            start: units(found.span.0),
            end: units(found.span.1),
            wrong: found.incorrect,
            right: found.correction,
            reason: found.explanation,
        })
        .collect()
}

/// Whether the fix turns "you do" into "we do".
fn is_we(wrong: &str, right: &str) -> bool {
    wrong.ends_with('ौ') && right.strip_suffix('ँ') == Some(wrong)
}

/// The right spelling of one word. Names may choose between ब and व, so बिपिन stays बिपिन.
pub fn correct(word: String) -> String {
    const YOU: [&str; 4] = ["तपाईँ", "तपाइँ", "तपाइं", "तपाइ"];
    if let Some(rest) = YOU.iter().find_map(|you| word.strip_prefix(you)) {
        return format!("तपाईं{rest}");
    }
    if let Some(rest) = word.strip_prefix("तपाई").filter(|rest| !rest.starts_with('ं')) {
        return format!("तपाईं{rest}");
    }
    let word = verbs(&word);
    match check(&word).pop() {
        Some(fix) if fix.wrong == word && fix.right.replace('व', "ब") != word.replace('व', "ब") => {
            fix.right
        }
        _ => word,
    }
}

/// Puts endings right that sound the same but have one spelling: गयेको is गएको, आउछ is आउँछ, and आउ is आऊ.
fn verbs(word: &str) -> String {
    const NOUNS: [&str; 7] = ["भाउ", "घाउ", "पाउ", "दाउ", "नाउ", "राउ", "चाउचाउ"];
    let mut right = word.replace("ाउछ", "ाउँछ").replace("ाउद", "ाउँद");
    if (right.ends_with("ाउ") || right == "आउ") && !NOUNS.contains(&word) {
        right.truncate(right.len() - 'उ'.len_utf8());
        right.push('ऊ');
    }
    right = right.replace("आउछ", "आउँछ").replace("आउद", "आउँद");
    if right.ends_with("हरु") {
        right.truncate(right.len() - 'ु'.len_utf8());
        right.push('ू');
    }
    let mut out = String::with_capacity(right.len());
    let mut letters = right.chars().peekable();
    let mut last = None;
    while let Some(c) = letters.next() {
        let joined = matches!(last, None | Some('\u{94d}'));
        if c == 'य' && !joined && letters.peek() == Some(&'े') {
            letters.next();
            out.push('ए');
        } else {
            out.push(c);
        }
        last = Some(c);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::{check, correct};

    #[test]
    fn finds_mistakes_and_where_they_are() {
        let fixes = check("म नेपालि हुँ");
        assert_eq!(fixes.len(), 1);
        assert_eq!((fixes[0].start, fixes[0].end), (2, 8));
        assert_eq!((fixes[0].wrong.as_str(), fixes[0].right.as_str()), ("नेपालि", "नेपाली"));
    }

    #[test]
    fn single_words_are_put_right() {
        for (wrong, right) in [
            ("हरु", "हरू"),
            ("तपाईलाई", "तपाईंलाई"),
            ("बिपिन", "बिपिन"),
            ("गयेको", "गएको"),
            ("थिये", "थिए"),
            ("प्रत्येक", "प्रत्येक"),
            ("येति", "येति"),
            ("आउछ", "आउँछ"),
            ("गाउछे", "गाउँछे"),
            ("बोलाउ", "बोलाऊ"),
            ("आउ", "आऊ"),
            ("भाउ", "भाउ"),
        ] {
            assert_eq!(correct(wrong.to_owned()), right);
        }
    }

    #[test]
    fn leaves_good_text_alone() {
        assert_eq!(check("मेरो नाम राम हो। म घर जान्छु। तिमी जान्छौ"), []);
    }

    #[test]
    fn we_and_you_are_told_apart() {
        assert_eq!(check("हामी घर जान्छौ")[0].right, "जान्छौँ");
    }
}
