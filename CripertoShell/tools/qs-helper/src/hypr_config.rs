use crate::utils;
use serde_json::{Map, Value};
use std::collections::{HashMap, HashSet};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

// ============================================================================
// Lua Tokenizer (byte-span preserving)
// ============================================================================

#[derive(Debug, Clone, PartialEq)]
enum TokKind {
    Ident(String),
    Number(String),
    Str(String),
    Symbol(char),
    DotDot,
    EqEq,
    Neq,
    Le,
    Ge,
}

#[derive(Debug, Clone)]
struct Token {
    kind: TokKind,
    start: usize,
    end: usize,
}

fn check_long_bracket(bytes: &[u8], pos: usize) -> Option<(usize, usize)> {
    if pos >= bytes.len() || bytes[pos] != b'[' {
        return None;
    }
    let mut i = pos + 1;
    let mut eq_count = 0usize;
    while i < bytes.len() && bytes[i] == b'=' {
        eq_count += 1;
        i += 1;
    }
    if i < bytes.len() && bytes[i] == b'[' {
        Some((eq_count, i + 1))
    } else {
        None
    }
}

fn find_long_bracket_end(bytes: &[u8], content_start: usize, eq_count: usize) -> usize {
    let mut i = content_start;
    while i < bytes.len() {
        if bytes[i] == b']' {
            let mut j = i + 1;
            let mut eqs = 0usize;
            while j < bytes.len() && bytes[j] == b'=' && eqs < eq_count {
                eqs += 1;
                j += 1;
            }
            if eqs == eq_count && j < bytes.len() && bytes[j] == b']' {
                return j + 1;
            }
        }
        i += 1;
    }
    bytes.len()
}

fn parse_quoted_string(src: &str, start: usize, quote: u8) -> (String, usize) {
    let bytes = src.as_bytes();
    let mut i = start + 1;
    let mut out = String::new();
    while i < bytes.len() {
        let b = bytes[i];
        if b == quote {
            return (out, i + 1);
        }
        if b == b'\\' {
            i += 1;
            if i >= bytes.len() {
                break;
            }
            match bytes[i] {
                b'a' => out.push('\x07'),
                b'b' => out.push('\x08'),
                b'f' => out.push('\x0c'),
                b'n' => out.push('\n'),
                b'r' => out.push('\r'),
                b't' => out.push('\t'),
                b'v' => out.push('\x0b'),
                b'\\' => out.push('\\'),
                b'"' => out.push('"'),
                b'\'' => out.push('\''),
                b'\n' => out.push('\n'),
                b'\r' => {
                    out.push('\n');
                    if i + 1 < bytes.len() && bytes[i + 1] == b'\n' {
                        i += 1;
                    }
                }
                b'x' => {
                    if i + 2 < bytes.len() {
                        if let Ok(hex) = std::str::from_utf8(&bytes[i + 1..i + 3]) {
                            if let Ok(v) = u8::from_str_radix(hex, 16) {
                                out.push(v as char);
                                i += 2;
                            }
                        }
                    }
                }
                b'z' => {
                    while i + 1 < bytes.len() && bytes[i + 1].is_ascii_whitespace() {
                        i += 1;
                    }
                }
                c if c.is_ascii_digit() => {
                    let mut val = (c - b'0') as u32;
                    let mut count = 1;
                    while count < 3 && i + 1 < bytes.len() && bytes[i + 1].is_ascii_digit() {
                        i += 1;
                        val = val * 10 + (bytes[i] - b'0') as u32;
                        count += 1;
                    }
                    if let Some(ch) = char::from_u32(val) {
                        out.push(ch);
                    }
                }
                other => out.push(other as char),
            }
            i += 1;
        } else {
            let ch = src[i..].chars().next().unwrap_or('\0');
            out.push(ch);
            i += ch.len_utf8();
        }
    }
    (out, bytes.len())
}

fn tokenize(src: &str) -> Vec<Token> {
    let bytes = src.as_bytes();
    let mut tokens = Vec::new();
    let mut i = 0;

    while i < bytes.len() {
        let b = bytes[i];

        if b.is_ascii_whitespace() {
            i += 1;
            continue;
        }

        // Comments: -- or --[[...]]
        if b == b'-' && i + 1 < bytes.len() && bytes[i + 1] == b'-' {
            if let Some((eqs, content_start)) = check_long_bracket(bytes, i + 2) {
                i = find_long_bracket_end(bytes, content_start, eqs);
            } else {
                i += 2;
                while i < bytes.len() && bytes[i] != b'\n' {
                    i += 1;
                }
            }
            continue;
        }

        // Long bracket strings: [[...]], [=[...]=]
        if b == b'[' {
            if let Some((eqs, content_start)) = check_long_bracket(bytes, i) {
                let end = find_long_bracket_end(bytes, content_start, eqs);
                let inner_end = if end >= eqs + 2 { end - (eqs + 2) } else { end };
                let mut text = &src[content_start.min(inner_end)..inner_end];
                if let Some(stripped) = text.strip_prefix('\n') {
                    text = stripped;
                } else if let Some(stripped) = text.strip_prefix("\r\n") {
                    text = stripped;
                }
                tokens.push(Token {
                    kind: TokKind::Str(text.to_string()),
                    start: i,
                    end,
                });
                i = end;
                continue;
            }
        }

        // Quoted strings
        if b == b'"' || b == b'\'' {
            let (s, end) = parse_quoted_string(src, i, b);
            tokens.push(Token {
                kind: TokKind::Str(s),
                start: i,
                end,
            });
            i = end;
            continue;
        }

        // Numbers (including 0x..., floats, scientific)
        if b.is_ascii_digit()
            || (b == b'.' && i + 1 < bytes.len() && bytes[i + 1].is_ascii_digit())
        {
            let start = i;
            if b == b'0' && i + 1 < bytes.len() && (bytes[i + 1] == b'x' || bytes[i + 1] == b'X') {
                i += 2;
                while i < bytes.len() && bytes[i].is_ascii_hexdigit() {
                    i += 1;
                }
            } else {
                while i < bytes.len() && (bytes[i].is_ascii_digit() || bytes[i] == b'.') {
                    if bytes[i] == b'.' && i + 1 < bytes.len() && bytes[i + 1] == b'.' {
                        break;
                    }
                    i += 1;
                }
                if i < bytes.len() && (bytes[i] == b'e' || bytes[i] == b'E') {
                    i += 1;
                    if i < bytes.len() && (bytes[i] == b'+' || bytes[i] == b'-') {
                        i += 1;
                    }
                    while i < bytes.len() && bytes[i].is_ascii_digit() {
                        i += 1;
                    }
                }
            }
            tokens.push(Token {
                kind: TokKind::Number(src[start..i].to_string()),
                start,
                end: i,
            });
            continue;
        }

        // Identifiers
        if b.is_ascii_alphabetic() || b == b'_' {
            let start = i;
            i += 1;
            while i < bytes.len() && (bytes[i].is_ascii_alphanumeric() || bytes[i] == b'_') {
                i += 1;
            }
            tokens.push(Token {
                kind: TokKind::Ident(src[start..i].to_string()),
                start,
                end: i,
            });
            continue;
        }

        // Multi-char operators
        if b == b'.' && i + 1 < bytes.len() && bytes[i + 1] == b'.' {
            tokens.push(Token {
                kind: TokKind::DotDot,
                start: i,
                end: i + 2,
            });
            i += 2;
            continue;
        }
        if b == b'=' && i + 1 < bytes.len() && bytes[i + 1] == b'=' {
            tokens.push(Token {
                kind: TokKind::EqEq,
                start: i,
                end: i + 2,
            });
            i += 2;
            continue;
        }
        if b == b'~' && i + 1 < bytes.len() && bytes[i + 1] == b'=' {
            tokens.push(Token {
                kind: TokKind::Neq,
                start: i,
                end: i + 2,
            });
            i += 2;
            continue;
        }
        if b == b'<' && i + 1 < bytes.len() && bytes[i + 1] == b'=' {
            tokens.push(Token {
                kind: TokKind::Le,
                start: i,
                end: i + 2,
            });
            i += 2;
            continue;
        }
        if b == b'>' && i + 1 < bytes.len() && bytes[i + 1] == b'=' {
            tokens.push(Token {
                kind: TokKind::Ge,
                start: i,
                end: i + 2,
            });
            i += 2;
            continue;
        }

        // Single-char symbol
        if b < 0x80 {
            tokens.push(Token {
                kind: TokKind::Symbol(b as char),
                start: i,
                end: i + 1,
            });
            i += 1;
        } else {
            let ch = src[i..].chars().next().unwrap_or('\0');
            i += ch.len_utf8();
        }
    }

    tokens
}

// ============================================================================
// Lua Value & Table AST
// ============================================================================

#[derive(Debug, Clone)]
enum LuaVal {
    Bool(bool),
    Int(i64),
    Float(f64),
    Str(String),
    Table(Vec<TableEntry>),
    RawExpr(Vec<String>), // normalized token strings for comparison
}

#[derive(Debug, Clone)]
struct TableEntry {
    key: Option<String>,
    val: LuaVal,
    start: usize,
    val_start: usize,
    val_end: usize,
    sep_end: usize, // end including trailing ',' or ';' if any
}

#[derive(Debug, Clone)]
struct HlConfigBlock {
    call_start: usize,
    call_end: usize,
    table_start: usize,
    table_end: usize,
    entries: Vec<TableEntry>,
}

#[derive(Debug, Clone)]
struct HlEnvCall {
    start: usize,
    end: usize,
    key: String,
    val: LuaVal,
    val_start: usize,
    val_end: usize,
    norm_tokens: Vec<String>,
}

fn tok_norm(t: &Token) -> String {
    match &t.kind {
        TokKind::Ident(s) => format!("I:{}", s),
        TokKind::Number(s) => format!("N:{}", s),
        TokKind::Str(s) => format!("S:{}", s),
        TokKind::Symbol(c) => format!("C:{}", c),
        TokKind::DotDot => "..".to_string(),
        TokKind::EqEq => "==".to_string(),
        TokKind::Neq => "~=".to_string(),
        TokKind::Le => "<=".to_string(),
        TokKind::Ge => ">=".to_string(),
    }
}

fn norm_slice(tokens: &[Token]) -> Vec<String> {
    tokens.iter().map(tok_norm).collect()
}

fn parse_lua_number(s: &str, neg: bool) -> Option<LuaVal> {
    if let Some(hex) = s.strip_prefix("0x").or_else(|| s.strip_prefix("0X")) {
        if let Ok(v) = i64::from_str_radix(hex, 16) {
            return Some(LuaVal::Int(if neg { -v } else { v }));
        }
        return None;
    }
    if !s.contains('.') && !s.contains('e') && !s.contains('E') {
        if let Ok(v) = s.parse::<i64>() {
            return Some(LuaVal::Int(if neg { -v } else { v }));
        }
    }
    if let Ok(v) = s.parse::<f64>() {
        return Some(LuaVal::Float(if neg { -v } else { v }));
    }
    None
}

fn find_matching_delim(tokens: &[Token], open_idx: usize, open: char, close: char) -> usize {
    let mut depth = 0usize;
    let mut i = open_idx;
    while i < tokens.len() {
        match tokens[i].kind {
            TokKind::Symbol(c) if c == open => depth += 1,
            TokKind::Symbol(c) if c == close => {
                depth = depth.saturating_sub(1);
                if depth == 0 {
                    return i;
                }
            }
            _ => {}
        }
        i += 1;
    }
    tokens.len().saturating_sub(1)
}

fn parse_expr(tokens: &[Token], mut idx: usize) -> (LuaVal, usize, usize, usize) {
    if idx >= tokens.len() {
        return (LuaVal::RawExpr(vec![]), idx, 0, 0);
    }
    let val_start = tokens[idx].start;

    // Single-token or unary-minus literal checks
    // First find end of expression at depth 0 (stopping at ',' ';' '}' ')')
    let expr_end_tok = {
        let mut j = idx;
        let mut b_depth = 0usize;
        let mut p_depth = 0usize;
        let mut s_depth = 0usize;
        while j < tokens.len() {
            match tokens[j].kind {
                TokKind::Symbol('{') => b_depth += 1,
                TokKind::Symbol('}') => {
                    if b_depth == 0 && p_depth == 0 && s_depth == 0 {
                        break;
                    }
                    b_depth = b_depth.saturating_sub(1);
                }
                TokKind::Symbol('(') => p_depth += 1,
                TokKind::Symbol(')') => {
                    if b_depth == 0 && p_depth == 0 && s_depth == 0 {
                        break;
                    }
                    p_depth = p_depth.saturating_sub(1);
                }
                TokKind::Symbol('[') => s_depth += 1,
                TokKind::Symbol(']') => s_depth = s_depth.saturating_sub(1),
                TokKind::Symbol(',') | TokKind::Symbol(';')
                    if b_depth == 0 && p_depth == 0 && s_depth == 0 =>
                {
                    break;
                }
                _ => {}
            }
            j += 1;
        }
        j
    };

    let slice = &tokens[idx..expr_end_tok];
    let val_end = if let Some(last) = slice.last() {
        last.end
    } else {
        val_start
    };

    let val = if slice.len() == 1 {
        match &slice[0].kind {
            TokKind::Ident(s) if s == "true" => LuaVal::Bool(true),
            TokKind::Ident(s) if s == "false" => LuaVal::Bool(false),
            TokKind::Str(s) => LuaVal::Str(s.clone()),
            TokKind::Number(n) => {
                parse_lua_number(n, false).unwrap_or_else(|| LuaVal::RawExpr(norm_slice(slice)))
            }
            TokKind::Symbol('{') => {
                let close_idx = find_matching_delim(tokens, idx, '{', '}');
                let entries = parse_table_entries(tokens, idx + 1, close_idx);
                idx = close_idx + 1;
                return (
                    LuaVal::Table(entries),
                    idx,
                    val_start,
                    tokens[close_idx].end,
                );
            }
            _ => LuaVal::RawExpr(norm_slice(slice)),
        }
    } else if slice.len() == 2 {
        if let (TokKind::Symbol('-'), TokKind::Number(n)) = (&slice[0].kind, &slice[1].kind) {
            parse_lua_number(n, true).unwrap_or_else(|| LuaVal::RawExpr(norm_slice(slice)))
        } else {
            LuaVal::RawExpr(norm_slice(slice))
        }
    } else if matches!(slice.first().map(|t| &t.kind), Some(TokKind::Symbol('{')))
        && find_matching_delim(tokens, idx, '{', '}') + 1 == expr_end_tok
    {
        let close_idx = find_matching_delim(tokens, idx, '{', '}');
        let entries = parse_table_entries(tokens, idx + 1, close_idx);
        return (
            LuaVal::Table(entries),
            close_idx + 1,
            val_start,
            tokens[close_idx].end,
        );
    } else {
        LuaVal::RawExpr(norm_slice(slice))
    };

    (val, expr_end_tok, val_start, val_end)
}

fn parse_table_entries(tokens: &[Token], start_idx: usize, end_idx: usize) -> Vec<TableEntry> {
    let mut entries = Vec::new();
    let mut i = start_idx;

    while i < end_idx {
        // Skip stray separators
        if matches!(
            tokens[i].kind,
            TokKind::Symbol(',') | TokKind::Symbol(';')
        ) {
            i += 1;
            continue;
        }

        let entry_start = tokens[i].start;
        let mut key: Option<String> = None;

        // Check `ident = expr`
        if i + 1 < end_idx {
            if let (TokKind::Ident(k), TokKind::Symbol('=')) =
                (&tokens[i].kind, &tokens[i + 1].kind)
            {
                key = Some(k.clone());
                i += 2;
            } else if matches!(tokens[i].kind, TokKind::Symbol('[')) && i + 3 < end_idx {
                if let (TokKind::Str(k), TokKind::Symbol(']'), TokKind::Symbol('=')) = (
                    &tokens[i + 1].kind,
                    &tokens[i + 2].kind,
                    &tokens[i + 3].kind,
                ) {
                    key = Some(k.clone());
                    i += 4;
                }
            }
        }

        let (val, next_i, val_start, val_end) = parse_expr(tokens, i);
        i = next_i;

        let mut sep_end = val_end;
        if i < end_idx
            && matches!(
                tokens[i].kind,
                TokKind::Symbol(',') | TokKind::Symbol(';')
            )
        {
            sep_end = tokens[i].end;
            i += 1;
        }

        entries.push(TableEntry {
            key,
            val,
            start: entry_start,
            val_start,
            val_end,
            sep_end,
        });
    }

    entries
}

// ============================================================================
// Top-level Statement Scanner
// ============================================================================

#[derive(Debug, Clone)]
enum TopStmt {
    HlConfig(HlConfigBlock),
    HlEnv(HlEnvCall),
    HlHook {
        start: usize,
        end: usize,
        norm_tokens: Vec<String>,
    },
    LocalDecl {
        names: Vec<String>,
        start: usize,
        end: usize,
        norm_tokens: Vec<String>,
    },
    IfBlock {
        start: usize,
        end: usize,
        norm_tokens: Vec<String>,
        body_norm_tokens: Vec<String>,
    },
    Other {
        start: usize,
        end: usize,
    },
}

impl TopStmt {
    fn span(&self) -> (usize, usize) {
        match self {
            TopStmt::HlConfig(b) => (b.call_start, b.call_end),
            TopStmt::HlEnv(e) => (e.start, e.end),
            TopStmt::HlHook { start, end, .. }
            | TopStmt::LocalDecl { start, end, .. }
            | TopStmt::IfBlock { start, end, .. }
            | TopStmt::Other { start, end, .. } => (*start, *end),
        }
    }
}

fn scan_top_stmts(tokens: &[Token]) -> Vec<TopStmt> {
    let mut stmts = Vec::new();
    let mut i = 0;

    while i < tokens.len() {
        if matches!(tokens[i].kind, TokKind::Symbol(';')) {
            i += 1;
            continue;
        }

        // 1. Check `local function <name>(...) ... end`
        if matches!(&tokens[i].kind, TokKind::Ident(s) if s == "local") {
            let start = tokens[i].start;
            if i + 1 < tokens.len()
                && matches!(&tokens[i + 1].kind, TokKind::Ident(s) if s == "function")
            {
                let mut names = Vec::new();
                if i + 2 < tokens.len() {
                    if let TokKind::Ident(n) = &tokens[i + 2].kind {
                        names.push(n.clone());
                    }
                }
                let end_tok = scan_block_end(tokens, i + 1);
                let end = tokens[end_tok].end;
                stmts.push(TopStmt::LocalDecl {
                    names,
                    start,
                    end,
                    norm_tokens: norm_slice(&tokens[i..=end_tok]),
                });
                i = end_tok + 1;
                continue;
            }

            // `local a, b = ...`
            let mut names = Vec::new();
            let mut j = i + 1;
            while j < tokens.len() {
                if let TokKind::Ident(n) = &tokens[j].kind {
                    names.push(n.clone());
                    j += 1;
                    if j < tokens.len() && matches!(tokens[j].kind, TokKind::Symbol(',')) {
                        j += 1;
                        continue;
                    }
                }
                break;
            }
            let stmt_end_tok = scan_simple_stmt_end(tokens, i);
            let end = tokens[stmt_end_tok].end;
            stmts.push(TopStmt::LocalDecl {
                names,
                start,
                end,
                norm_tokens: norm_slice(&tokens[i..=stmt_end_tok]),
            });
            i = stmt_end_tok + 1;
            continue;
        }

        // 2. Check `if ... then ... end`
        if matches!(&tokens[i].kind, TokKind::Ident(s) if s == "if") {
            let start = tokens[i].start;
            let end_tok = scan_block_end(tokens, i);
            let end = tokens[end_tok].end;
            // Find `then` for body_norm_tokens
            let mut then_idx = i + 1;
            while then_idx < end_tok {
                if matches!(&tokens[then_idx].kind, TokKind::Ident(s) if s == "then") {
                    break;
                }
                then_idx += 1;
            }
            let body_norm_tokens = if then_idx + 1 < end_tok {
                norm_slice(&tokens[then_idx + 1..end_tok])
            } else {
                vec![]
            };
            stmts.push(TopStmt::IfBlock {
                start,
                end,
                norm_tokens: norm_slice(&tokens[i..=end_tok]),
                body_norm_tokens,
            });
            i = end_tok + 1;
            continue;
        }

        // 3. Check `function ... end`, `for ... end`, `while ... end`, `do ... end`
        if matches!(
            &tokens[i].kind,
            TokKind::Ident(s) if matches!(s.as_str(), "function" | "for" | "while" | "do")
        ) {
            let start = tokens[i].start;
            let end_tok = scan_block_end(tokens, i);
            let end = tokens[end_tok].end;
            stmts.push(TopStmt::Other { start, end });
            i = end_tok + 1;
            continue;
        }

        // 4. Check `hl.<method>(...)`
        if i + 4 < tokens.len()
            && matches!(&tokens[i].kind, TokKind::Ident(s) if s == "hl")
            && matches!(tokens[i + 1].kind, TokKind::Symbol('.'))
            && matches!(tokens[i + 3].kind, TokKind::Symbol('('))
        {
            if let TokKind::Ident(method) = &tokens[i + 2].kind {
                let call_start = tokens[i].start;
                let close_paren = find_matching_delim(tokens, i + 3, '(', ')');
                let call_end = tokens[close_paren].end;

                if method == "config"
                    && i + 4 < close_paren
                    && matches!(tokens[i + 4].kind, TokKind::Symbol('{'))
                {
                    let close_brace = find_matching_delim(tokens, i + 4, '{', '}');
                    if close_brace < close_paren {
                        let entries = parse_table_entries(tokens, i + 5, close_brace);
                        stmts.push(TopStmt::HlConfig(HlConfigBlock {
                            call_start,
                            call_end,
                            table_start: tokens[i + 4].start,
                            table_end: tokens[close_brace].end,
                            entries,
                        }));
                        i = close_paren + 1;
                        continue;
                    }
                } else if method == "env" && i + 5 < close_paren {
                    if let (TokKind::Str(k), TokKind::Symbol(',')) =
                        (&tokens[i + 4].kind, &tokens[i + 5].kind)
                    {
                        let (val, _, val_start, val_end) = parse_expr(tokens, i + 6);
                        stmts.push(TopStmt::HlEnv(HlEnvCall {
                            start: call_start,
                            end: call_end,
                            key: k.clone(),
                            val,
                            val_start,
                            val_end,
                            norm_tokens: norm_slice(&tokens[i..=close_paren]),
                        }));
                        i = close_paren + 1;
                        continue;
                    }
                } else if matches!(
                    method.as_str(),
                    "window_rule" | "layer_rule" | "curve" | "animation" | "gesture"
                ) {
                    stmts.push(TopStmt::HlHook {
                        start: call_start,
                        end: call_end,
                        norm_tokens: norm_slice(&tokens[i..=close_paren]),
                    });
                    i = close_paren + 1;
                    continue;
                }
            }
        }

        // 5. Fallback simple statement
        let start = tokens[i].start;
        let end_tok = scan_simple_stmt_end(tokens, i);
        let end = tokens[end_tok].end;
        stmts.push(TopStmt::Other { start, end });
        i = end_tok + 1;
    }

    stmts
}

fn scan_block_end(tokens: &[Token], start_idx: usize) -> usize {
    let mut depth = 0usize;
    let mut b_depth = 0usize;
    let mut p_depth = 0usize;
    let mut i = start_idx;
    let mut expect_do_from_loop = false;

    while i < tokens.len() {
        match &tokens[i].kind {
            TokKind::Symbol('{') => b_depth += 1,
            TokKind::Symbol('}') => b_depth = b_depth.saturating_sub(1),
            TokKind::Symbol('(') => p_depth += 1,
            TokKind::Symbol(')') => p_depth = p_depth.saturating_sub(1),
            TokKind::Ident(s) if b_depth == 0 && p_depth == 0 => match s.as_str() {
                "if" | "function" => depth += 1,
                "for" | "while" => {
                    depth += 1;
                    expect_do_from_loop = true;
                }
                "do" => {
                    if expect_do_from_loop {
                        expect_do_from_loop = false;
                    } else {
                        depth += 1;
                    }
                }
                "repeat" => depth += 1,
                "end" | "until" => {
                    depth = depth.saturating_sub(1);
                    if depth == 0 {
                        return i;
                    }
                }
                _ => {}
            },
            _ => {}
        }
        i += 1;
    }
    tokens.len().saturating_sub(1)
}

fn scan_simple_stmt_end(tokens: &[Token], start_idx: usize) -> usize {
    let mut b_depth = 0usize;
    let mut p_depth = 0usize;
    let mut s_depth = 0usize;
    let mut i = start_idx;

    while i < tokens.len() {
        match &tokens[i].kind {
            TokKind::Symbol('{') => b_depth += 1,
            TokKind::Symbol('}') => b_depth = b_depth.saturating_sub(1),
            TokKind::Symbol('(') => p_depth += 1,
            TokKind::Symbol(')') => p_depth = p_depth.saturating_sub(1),
            TokKind::Symbol('[') => s_depth += 1,
            TokKind::Symbol(']') => s_depth = s_depth.saturating_sub(1),
            TokKind::Symbol(';') if b_depth == 0 && p_depth == 0 && s_depth == 0 => {
                return i;
            }
            _ => {}
        }

        // Check if next token starts a new statement at depth 0
        if b_depth == 0 && p_depth == 0 && s_depth == 0 && i + 1 < tokens.len() {
            let cur_is_cont = matches!(
                &tokens[i].kind,
                TokKind::Symbol('=')
                    | TokKind::Symbol(',')
                    | TokKind::Symbol('.')
                    | TokKind::Symbol(':')
                    | TokKind::Symbol('+')
                    | TokKind::Symbol('-')
                    | TokKind::Symbol('*')
                    | TokKind::Symbol('/')
                    | TokKind::DotDot
                    | TokKind::EqEq
                    | TokKind::Neq
                    | TokKind::Le
                    | TokKind::Ge
                    | TokKind::Symbol('<')
                    | TokKind::Symbol('>')
            ) || matches!(
                &tokens[i].kind,
                TokKind::Ident(s) if matches!(s.as_str(), "local" | "and" | "or" | "not" | "return")
            );

            if !cur_is_cont {
                let next_is_cont = matches!(
                    &tokens[i + 1].kind,
                    TokKind::Symbol('=')
                        | TokKind::Symbol('(')
                        | TokKind::Symbol('{')
                        | TokKind::Symbol('[')
                        | TokKind::Symbol('.')
                        | TokKind::Symbol(':')
                        | TokKind::Symbol(',')
                        | TokKind::Symbol('+')
                        | TokKind::Symbol('-')
                        | TokKind::Symbol('*')
                        | TokKind::Symbol('/')
                        | TokKind::DotDot
                        | TokKind::EqEq
                        | TokKind::Neq
                        | TokKind::Le
                        | TokKind::Ge
                        | TokKind::Symbol('<')
                        | TokKind::Symbol('>')
                ) || matches!(
                    &tokens[i + 1].kind,
                    TokKind::Ident(s) if matches!(s.as_str(), "and" | "or")
                );

                // Also if current token is `)` or `}` or literal/ident and next is ident/keyword
                if !next_is_cont {
                    return i;
                }
            }
        }
        i += 1;
    }
    tokens.len().saturating_sub(1)
}

// ============================================================================
// Conversion LuaVal <-> serde_json::Value & Equality
// ============================================================================

fn lua_val_to_json(val: &LuaVal) -> Option<Value> {
    match val {
        LuaVal::Bool(b) => Some(Value::Bool(*b)),
        LuaVal::Int(i) => Some(Value::Number((*i).into())),
        LuaVal::Float(f) => serde_json::Number::from_f64(*f).map(Value::Number),
        LuaVal::Str(s) => Some(Value::String(s.clone())),
        LuaVal::Table(entries) => {
            if entries.is_empty() {
                return Some(Value::Object(Map::new()));
            }
            let has_keys = entries.iter().any(|e| e.key.is_some());
            if has_keys {
                let mut map = Map::new();
                for e in entries {
                    if let Some(k) = &e.key {
                        if let Some(jv) = lua_val_to_json(&e.val) {
                            map.insert(k.clone(), jv);
                        }
                    }
                }
                Some(Value::Object(map))
            } else {
                let mut arr = Vec::new();
                for e in entries {
                    if let Some(jv) = lua_val_to_json(&e.val) {
                        arr.push(jv);
                    }
                }
                Some(Value::Array(arr))
            }
        }
        LuaVal::RawExpr(_) => None,
    }
}

fn json_deep_merge(base: &mut Value, overlay: &Value) {
    match (base, overlay) {
        (Value::Object(bmap), Value::Object(omap)) => {
            for (k, v) in omap {
                match bmap.get_mut(k) {
                    Some(existing) if existing.is_object() && v.is_object() => {
                        json_deep_merge(existing, v);
                    }
                    _ => {
                        bmap.insert(k.clone(), v.clone());
                    }
                }
            }
        }
        (b, o) => *b = o.clone(),
    }
}

fn json_eq(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Bool(x), Value::Bool(y)) => x == y,
        (Value::String(x), Value::String(y)) => x == y,
        (Value::Number(x), Value::Number(y)) => {
            if let (Some(ix), Some(iy)) = (x.as_i64(), y.as_i64()) {
                return ix == iy;
            }
            if let (Some(fx), Some(fy)) = (x.as_f64(), y.as_f64()) {
                return (fx - fy).abs() < 1e-6;
            }
            false
        }
        (Value::Array(ax), Value::Array(ay)) => {
            ax.len() == ay.len() && ax.iter().zip(ay.iter()).all(|(x, y)| json_eq(x, y))
        }
        (Value::Object(mx), Value::Object(my)) => {
            mx.len() == my.len()
                && mx
                    .iter()
                    .all(|(k, vx)| my.get(k).map_or(false, |vy| json_eq(vx, vy)))
        }
        (Value::Null, Value::Null) => true,
        _ => false,
    }
}

fn lua_val_eq(a: &LuaVal, b: &LuaVal) -> bool {
    match (a, b) {
        (LuaVal::RawExpr(ta), LuaVal::RawExpr(tb)) => ta == tb,
        (LuaVal::Table(ea), LuaVal::Table(eb)) => {
            if ea.len() != eb.len() {
                return false;
            }
            let a_map: HashMap<Option<&str>, &LuaVal> =
                ea.iter().map(|e| (e.key.as_deref(), &e.val)).collect();
            let b_map: HashMap<Option<&str>, &LuaVal> =
                eb.iter().map(|e| (e.key.as_deref(), &e.val)).collect();
            if a_map.len() != b_map.len() {
                return false;
            }
            // If positional array, compare in order
            if ea.iter().all(|e| e.key.is_none()) && eb.iter().all(|e| e.key.is_none()) {
                return ea.iter().zip(eb.iter()).all(|(x, y)| lua_val_eq(&x.val, &y.val));
            }
            a_map
                .iter()
                .all(|(k, va)| b_map.get(k).map_or(false, |vb| lua_val_eq(va, vb)))
        }
        _ => match (lua_val_to_json(a), lua_val_to_json(b)) {
            (Some(ja), Some(jb)) => json_eq(&ja, &jb),
            _ => false,
        },
    }
}

// ============================================================================
// Read Logic
// ============================================================================

fn extract_config_json(src: &str, file_kind: &str) -> Value {
    if file_kind == "keybinduser" {
        return extract_keybinduser_json(src);
    }
    let tokens = tokenize(src);
    let stmts = scan_top_stmts(&tokens);
    let mut root = Value::Object(Map::new());

    if file_kind == "env" {
        let mut map = Map::new();
        for s in &stmts {
            if let TopStmt::HlEnv(e) = s {
                if let Some(jv) = lua_val_to_json(&e.val) {
                    map.insert(e.key.clone(), jv);
                }
            }
        }
        return Value::Object(map);
    }

    for s in &stmts {
        if let TopStmt::HlConfig(block) = s {
            let obj = lua_val_to_json(&LuaVal::Table(block.entries.clone()))
                .unwrap_or_else(|| Value::Object(Map::new()));
            json_deep_merge(&mut root, &obj);
        }
    }
    root
}

fn extract_keybinduser_json(src: &str) -> Value {
    let mut shortcuts = Map::new();
    let mut last_name: Option<String> = None;
    for line in src.lines() {
        let trimmed = line.trim();
        if let Some(pos) = trimmed.find("--Name:") {
            let rest = trimmed[pos + 7..].trim();
            if let Some(q1) = rest.find('"') {
                if let Some(q2) = rest[q1 + 1..].find('"') {
                    last_name = Some(rest[q1 + 1..q1 + 1 + q2].to_string());
                }
            }
        } else if let Some(name) = last_name.as_ref() {
            if let Some(pos) = trimmed.find("hl.dsp.exec_cmd(") {
                let after = &trimmed[pos + "hl.dsp.exec_cmd(".len()..];
                let after_trim = after.trim_start();
                if let Some(first) = after_trim.bytes().next() {
                    if first == b'"' || first == b'\'' {
                        let (cmd, _) = parse_quoted_string(after_trim, 0, first);
                        shortcuts.insert(name.clone(), Value::String(cmd));
                        last_name = None;
                    }
                }
            } else if !trimmed.is_empty() && !trimmed.starts_with("--") {
                last_name = None;
            }
        }
    }
    let mut out = Map::new();
    out.insert("shortcuts".to_string(), Value::Object(shortcuts));
    Value::Object(out)
}

fn hypr_dir() -> Result<PathBuf, String> {
    let cfg = utils::xdg_config_home().ok_or_else(|| "HOME no definido".to_string())?;
    Ok(cfg.join("hypr"))
}

fn state_dir() -> Result<PathBuf, String> {
    if let Ok(xdg) = env::var("XDG_STATE_HOME") {
        let trimmed = xdg.trim();
        if !trimmed.is_empty() {
            return Ok(PathBuf::from(trimmed));
        }
    }
    let home = utils::home_dir().ok_or_else(|| "HOME no definido".to_string())?;
    Ok(home.join(".local").join("state"))
}

fn run_read(hypr: &Path) -> Result<(), String> {
    let files = ["theme", "input", "windows", "env", "keybinduser"];
    let mut defaults_map = Map::new();
    let mut overrides_map = Map::new();
    let mut effective_map = Map::new();

    for f in files {
        let def_path = hypr.join("defaults").join(format!("{}.lua", f));
        let loc_path = hypr.join("local").join(format!("{}.local.lua", f));

        let def_val = fs::read_to_string(&def_path)
            .map(|s| extract_config_json(&s, f))
            .unwrap_or_else(|_| Value::Object(Map::new()));
        let ov_val = fs::read_to_string(&loc_path)
            .map(|s| extract_config_json(&s, f))
            .unwrap_or_else(|_| Value::Object(Map::new()));

        let mut eff_val = def_val.clone();
        json_deep_merge(&mut eff_val, &ov_val);

        defaults_map.insert(f.to_string(), def_val);
        overrides_map.insert(f.to_string(), ov_val);
        effective_map.insert(f.to_string(), eff_val);
    }

    let mut root = Map::new();
    root.insert("defaults".to_string(), Value::Object(defaults_map));
    root.insert("overrides".to_string(), Value::Object(overrides_map));
    root.insert("effective".to_string(), Value::Object(effective_map));
    println!("{}", Value::Object(root));
    Ok(())
}

// ============================================================================
// Lua Formatting & Patching Engine
// ============================================================================

fn format_lua_string(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for ch in s.chars() {
        match ch {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\x{:02x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn format_lua_key(k: &str) -> String {
    let is_ident = !k.is_empty()
        && k.bytes()
            .enumerate()
            .all(|(i, b)| (b.is_ascii_alphabetic() || b == b'_') || (i > 0 && b.is_ascii_digit()))
        && !matches!(
            k,
            "and"
                | "break"
                | "do"
                | "else"
                | "elseif"
                | "end"
                | "false"
                | "for"
                | "function"
                | "if"
                | "in"
                | "local"
                | "nil"
                | "not"
                | "or"
                | "repeat"
                | "return"
                | "then"
                | "true"
                | "until"
                | "while"
        );
    if is_ident {
        k.to_string()
    } else {
        format!("[{}]", format_lua_string(k))
    }
}

fn format_lua_value(v: &Value, indent: usize) -> String {
    match v {
        Value::Bool(b) => if *b { "true" } else { "false" }.to_string(),
        Value::Number(n) => n.to_string(),
        Value::String(s) => format_lua_string(s),
        Value::Array(arr) => {
            let items: Vec<String> = arr.iter().map(|x| format_lua_value(x, indent)).collect();
            format!("{{ {} }}", items.join(", "))
        }
        Value::Object(map) => {
            if map.is_empty() {
                return "{}".to_string();
            }
            let pad = "\t".repeat(indent + 1);
            let close_pad = "\t".repeat(indent);
            let mut out = String::from("{\n");
            for (k, val) in map {
                out.push_str(&format!(
                    "{}{} = {},\n",
                    pad,
                    format_lua_key(k),
                    format_lua_value(val, indent + 1)
                ));
            }
            out.push_str(&format!("{}}}", close_pad));
            out
        }
        Value::Null => "nil".to_string(),
    }
}

fn build_nested_lua_value(path: &[String], val: &Value, indent: usize) -> String {
    if path.is_empty() {
        return format_lua_value(val, indent);
    }
    let pad = "\t".repeat(indent + 1);
    let close_pad = "\t".repeat(indent);
    let inner = build_nested_lua_value(&path[1..], val, indent + 1);
    format!(
        "{{\n{}{} = {},\n{}}}",
        pad,
        format_lua_key(&path[0]),
        inner,
        close_pad
    )
}

fn detect_indent_at(src: &str, byte_pos: usize) -> String {
    let prefix = &src[..byte_pos.min(src.len())];
    let line_start = prefix.rfind('\n').map(|p| p + 1).unwrap_or(0);
    let mut indent = String::new();
    for b in src[line_start..byte_pos].bytes() {
        if b == b' ' || b == b'\t' {
            indent.push(b as char);
        } else {
            break;
        }
    }
    indent
}

fn line_has_only_whitespace_around(src: &str, start: usize, end: usize) -> Option<(usize, usize)> {
    let line_start = src[..start].rfind('\n').map(|p| p + 1).unwrap_or(0);
    let line_end_nl = src[end..]
        .find('\n')
        .map(|p| end + p + 1)
        .unwrap_or(src.len());
    let before = &src[line_start..start];
    let after = &src[end..line_end_nl];
    if before.chars().all(|c| c == ' ' || c == '\t')
        && after.chars().all(|c| c == ' ' || c == '\t' || c == '\r' || c == '\n')
    {
        Some((line_start, line_end_nl))
    } else {
        None
    }
}

fn remove_span_clean(src: &str, start: usize, sep_end: usize) -> String {
    let (del_start, del_end) =
        if let Some((ls, le)) = line_has_only_whitespace_around(src, start, sep_end) {
            (ls, le)
        } else {
            let mut e = sep_end;
            while e < src.len() && (src.as_bytes()[e] == b' ' || src.as_bytes()[e] == b'\t') {
                e += 1;
            }
            (start, e)
        };
    let mut out = String::with_capacity(src.len() - (del_end - del_start));
    out.push_str(&src[..del_start]);
    out.push_str(&src[del_end..]);
    out
}

fn collapse_blank_lines(src: &str) -> String {
    let mut out = String::with_capacity(src.len());
    let mut blank_run = 0usize;
    for line in src.split_inclusive('\n') {
        if line.trim().is_empty() {
            blank_run += 1;
            if blank_run <= 1 && !out.is_empty() {
                out.push_str("\n");
            }
        } else {
            blank_run = 0;
            out.push_str(line);
        }
    }
    out.trim().to_string()
}

fn flatten_patch_leaves(obj: &Map<String, Value>, prefix: Vec<String>, out: &mut Vec<(Vec<String>, Value)>) {
    for (k, v) in obj {
        let mut path = prefix.clone();
        for seg in k.split('.') {
            if !seg.is_empty() {
                path.push(seg.to_string());
            }
        }
        match v {
            Value::Object(sub) if !sub.is_empty() => {
                flatten_patch_leaves(sub, path, out);
            }
            _ => out.push((path, v.clone())),
        }
    }
}

fn lookup_json_path<'a>(root: &'a Value, path: &[String]) -> Option<&'a Value> {
    let mut cur = root;
    for seg in path {
        cur = cur.as_object()?.get(seg)?;
    }
    Some(cur)
}

/// Remove a key at `path` from all `hl.config` blocks in `src`, pruning empty parent tables and empty `hl.config({})`.
fn delete_config_path(mut src: String, path: &[String]) -> String {
    loop {
        let tokens = tokenize(&src);
        let stmts = scan_top_stmts(&tokens);
        let mut changed = false;

        for s in stmts.iter().rev() {
            if let TopStmt::HlConfig(block) = s {
                if let Some(new_src) = delete_in_entries(&src, &block.entries, path, Some(block)) {
                    src = new_src;
                    changed = true;
                    break;
                }
            }
        }

        if !changed {
            break;
        }
    }
    src
}

fn delete_in_entries(
    src: &str,
    entries: &[TableEntry],
    path: &[String],
    root_block: Option<&HlConfigBlock>,
) -> Option<String> {
    if path.is_empty() {
        return None;
    }
    for e in entries.iter().rev() {
        if e.key.as_deref() == Some(path[0].as_str()) {
            if path.len() == 1 {
                if entries.len() == 1 {
                    if let Some(block) = root_block {
                        return Some(remove_span_clean(src, block.call_start, block.call_end));
                    }
                    // Empty parent table will be pruned by returning a sentinel; caller handles it
                    return Some(remove_span_clean(src, e.start, e.sep_end));
                }
                return Some(remove_span_clean(src, e.start, e.sep_end));
            } else if let LuaVal::Table(sub_entries) = &e.val {
                if let Some(updated) = delete_in_entries(src, sub_entries, &path[1..], None) {
                    // Check if sub_entries became empty
                    if sub_entries.len() == 1 {
                        // Prune this parent table entry too!
                        if entries.len() == 1 {
                            if let Some(block) = root_block {
                                return Some(remove_span_clean(
                                    src,
                                    block.call_start,
                                    block.call_end,
                                ));
                            }
                        }
                        return Some(remove_span_clean(src, e.start, e.sep_end));
                    }
                    return Some(updated);
                }
            }
        }
    }
    None
}

/// Set/update a key at `path` in `src` (in the last matching `hl.config` block, or creating a new block).
fn set_config_path(src: &str, path: &[String], val: &Value) -> String {
    if path.is_empty() {
        return src.to_string();
    }
    let tokens = tokenize(src);
    let stmts = scan_top_stmts(&tokens);

    // Find last HlConfig block
    let blocks: Vec<&HlConfigBlock> = stmts
        .iter()
        .filter_map(|s| match s {
            TopStmt::HlConfig(b) => Some(b),
            _ => None,
        })
        .collect();

    if let Some(last_block) = blocks.last() {
        if let Some(updated) =
            upsert_in_table(src, &last_block.entries, last_block.table_start, last_block.table_end, path, val, 0)
        {
            return updated;
        }
    }

    // No HlConfig block exists yet: append one
    let formatted = build_nested_lua_value(path, val, 0);
    let block_str = format!("hl.config({})", formatted);
    let trimmed = src.trim_end();
    if trimmed.is_empty() {
        format!("{}\n", block_str)
    } else {
        format!("{}\n\n{}\n", trimmed, block_str)
    }
}

fn upsert_in_table(
    src: &str,
    entries: &[TableEntry],
    table_start: usize,
    table_end: usize,
    path: &[String],
    val: &Value,
    indent_depth: usize,
) -> Option<String> {
    let key = &path[0];
    if let Some(existing) = entries.iter().rev().find(|e| e.key.as_deref() == Some(key.as_str())) {
        if path.len() == 1 {
            let formatted = format_lua_value(val, indent_depth + 1);
            let mut out = String::with_capacity(src.len() + formatted.len());
            out.push_str(&src[..existing.val_start]);
            out.push_str(&formatted);
            out.push_str(&src[existing.val_end..]);
            return Some(out);
        } else if let LuaVal::Table(sub_entries) = &existing.val {
            return upsert_in_table(
                src,
                sub_entries,
                existing.val_start,
                existing.val_end,
                &path[1..],
                val,
                indent_depth + 1,
            );
        } else {
            // Existing key was not a table; replace it with nested table
            let formatted = build_nested_lua_value(&path[1..], val, indent_depth + 1);
            let mut out = String::with_capacity(src.len() + formatted.len());
            out.push_str(&src[..existing.val_start]);
            out.push_str(&formatted);
            out.push_str(&src[existing.val_end..]);
            return Some(out);
        }
    }

    // Key does not exist in this table: insert before closing `}`
    let close_brace = table_end.saturating_sub(1);
    let child_indent = if let Some(first) = entries.first() {
        detect_indent_at(src, first.start)
    } else {
        "\t".repeat(indent_depth + 1)
    };
    let close_indent = "\t".repeat(indent_depth);
    let formatted_val = build_nested_lua_value(&path[1..], val, indent_depth + 1);
    let new_entry = format!("{} = {},", format_lua_key(key), formatted_val);

    // Check if table is single-line `{ ... }`
    let table_slice = &src[table_start..table_end];
    if !table_slice.contains('\n') {
        let mut out = String::with_capacity(src.len() + new_entry.len() + 16);
        if let Some(last) = entries.last() {
            let needs_comma = last.sep_end == last.val_end;
            out.push_str(&src[..last.sep_end]);
            if needs_comma {
                out.push(',');
            }
            out.push_str(&format!(" {} ", new_entry));
            out.push_str(&src[last.sep_end..]);
        } else {
            out.push_str(&src[..table_start + 1]);
            out.push_str(&format!(" {} ", new_entry));
            out.push_str(&src[close_brace..]);
        }
        return Some(out);
    }

    // Multi-line table: ensure last entry has comma if needed, insert on new line before `}`
    let mut prefix_end = close_brace;
    let mut add_comma = false;
    if let Some(last) = entries.last() {
        if last.sep_end == last.val_end {
            prefix_end = last.val_end;
            add_comma = true;
        }
    }

    let mut out = String::with_capacity(src.len() + new_entry.len() + 32);
    if add_comma {
        out.push_str(&src[..prefix_end]);
        out.push(',');
        let rest_before_close = &src[prefix_end..close_brace];
        let trimmed_rest = rest_before_close.trim_end_matches(|c| c == ' ' || c == '\t');
        out.push_str(trimmed_rest);
        if !trimmed_rest.ends_with('\n') {
            out.push('\n');
        }
        out.push_str(&format!("{}{}\n{}", child_indent, new_entry, close_indent));
        out.push_str(&src[close_brace..]);
    } else {
        let before_close = &src[..close_brace];
        let trimmed_before = before_close.trim_end_matches(|c| c == ' ' || c == '\t');
        out.push_str(trimmed_before);
        if !trimmed_before.ends_with('\n') {
            out.push('\n');
        }
        out.push_str(&format!("{}{}\n{}", child_indent, new_entry, close_indent));
        out.push_str(&src[close_brace..]);
    }
    Some(out)
}

fn patch_env_file(mut src: String, def_json: &Value, patch_obj: &Map<String, Value>) -> String {
    // Support either flat {"TERMINAL": "kitty"} or {"env": {"TERMINAL": "kitty"}}
    let flat: Map<String, Value> = if patch_obj.len() == 1 && patch_obj.contains_key("env") {
        patch_obj
            .get("env")
            .and_then(|v| v.as_object())
            .cloned()
            .unwrap_or_else(|| patch_obj.clone())
    } else {
        patch_obj.clone()
    };

    for (key, new_val) in &flat {
        let is_default = def_json
            .as_object()
            .and_then(|m| m.get(key))
            .map_or(false, |d| json_eq(new_val, d));

        if new_val.is_null() || is_default {
            // Delete hl.env("key", ...) from src
            loop {
                let tokens = tokenize(&src);
                let stmts = scan_top_stmts(&tokens);
                let mut removed = false;
                for s in stmts.iter().rev() {
                    if let TopStmt::HlEnv(e) = s {
                        if e.key == *key {
                            src = remove_span_clean(&src, e.start, e.end);
                            removed = true;
                            break;
                        }
                    }
                }
                if !removed {
                    break;
                }
            }
        } else {
            let formatted_val = format_lua_value(new_val, 0);
            let tokens = tokenize(&src);
            let stmts = scan_top_stmts(&tokens);
            let existing = stmts.iter().rev().find_map(|s| match s {
                TopStmt::HlEnv(e) if e.key == *key => Some(e),
                _ => None,
            });

            if let Some(e) = existing {
                let mut out = String::with_capacity(src.len() + formatted_val.len());
                out.push_str(&src[..e.val_start]);
                out.push_str(&formatted_val);
                out.push_str(&src[e.val_end..]);
                src = out;
            } else {
                let call = format!("hl.env({}, {})", format_lua_string(key), formatted_val);
                let trimmed = src.trim_end();
                src = if trimmed.is_empty() {
                    format!("{}\n", call)
                } else {
                    format!("{}\n{}\n", trimmed, call)
                };
            }
        }
    }

    let cleaned = collapse_blank_lines(&src);
    if cleaned.is_empty() {
        String::new()
    } else {
        format!("{}\n", cleaned)
    }
}

fn extract_animation_specs(src: &str) -> HashMap<String, (usize, usize, Value)> {
    let tokens = tokenize(src);
    let mut map = HashMap::new();
    let mut i = 0;
    while i + 4 < tokens.len() {
        if matches!(&tokens[i].kind, TokKind::Ident(s) if s == "hl")
            && matches!(tokens[i + 1].kind, TokKind::Symbol('.'))
            && matches!(&tokens[i + 2].kind, TokKind::Ident(m) if m == "animation")
            && matches!(tokens[i + 3].kind, TokKind::Symbol('('))
            && matches!(tokens[i + 4].kind, TokKind::Symbol('{'))
        {
            let call_start = tokens[i].start;
            let close_paren = find_matching_delim(&tokens, i + 3, '(', ')');
            let close_brace = find_matching_delim(&tokens, i + 4, '{', '}');
            let entries = parse_table_entries(&tokens, i + 5, close_brace);
            if let Some(jv) = lua_val_to_json(&LuaVal::Table(entries)) {
                if let Some(leaf) = jv.get("leaf").and_then(|v| v.as_str()) {
                    map.insert(leaf.to_string(), (call_start, tokens[close_paren].end, jv));
                }
            }
            i = close_paren + 1;
            continue;
        }
        i += 1;
    }
    map
}

fn format_inline_lua_table(obj: &Map<String, Value>) -> String {
    let mut parts = Vec::new();
    // Put "leaf" first if present for readability
    if let Some(leaf) = obj.get("leaf") {
        parts.push(format!("leaf = {}", format_lua_value(leaf, 0)));
    }
    for (k, v) in obj {
        if k == "leaf" {
            continue;
        }
        parts.push(format!("{} = {}", format_lua_key(k), format_lua_value(v, 0)));
    }
    format!("{{ {} }}", parts.join(", "))
}

fn patch_animations(mut src: String, def_src: &str, anims: &Map<String, Value>) -> String {
    let def_anims = extract_animation_specs(def_src);
    for (leaf, spec_val) in anims {
        let mut full_spec = match spec_val.as_object() {
            Some(m) => m.clone(),
            None => Map::new(),
        };
        if !spec_val.is_null() {
            full_spec
                .entry("leaf".to_string())
                .or_insert_with(|| Value::String(leaf.clone()));
        }
        let full_val = Value::Object(full_spec.clone());
        let is_default = def_anims
            .get(leaf)
            .map_or(false, |(_, _, dv)| json_eq(&full_val, dv));

        let loc_anims = extract_animation_specs(&src);
        if spec_val.is_null() || is_default {
            if let Some((start, end, _)) = loc_anims.get(leaf) {
                src = remove_span_clean(&src, *start, *end);
            }
        } else {
            let line = format!("hl.animation({})", format_inline_lua_table(&full_spec));
            if let Some((start, end, _)) = loc_anims.get(leaf) {
                let mut out = String::with_capacity(src.len() + line.len());
                out.push_str(&src[..*start]);
                out.push_str(&line);
                out.push_str(&src[*end..]);
                src = out;
            } else {
                let trimmed = src.trim_end();
                src = if trimmed.is_empty() {
                    format!("{}\n", line)
                } else {
                    format!("{}\n{}\n", trimmed, line)
                };
            }
        }
    }
    src
}

fn validate_lua_syntax(content: &str) -> Result<(), String> {
    if content.trim().is_empty() {
        return Ok(());
    }
    let tmp = env::temp_dir().join(format!("qs-helper-validate-{}.lua", std::process::id()));
    fs::write(&tmp, content).map_err(|e| format!("write validate tmp: {}", e))?;

    let res = if Command::new("luajit").arg("-v").output().is_ok() {
        Command::new("luajit")
            .arg("-bl")
            .arg(&tmp)
            .arg("/dev/null")
            .output()
    } else if Command::new("luac").arg("-v").output().is_ok() {
        Command::new("luac").arg("-p").arg(&tmp).output()
    } else {
        let _ = fs::remove_file(&tmp);
        return Ok(());
    };

    let _ = fs::remove_file(&tmp);

    match res {
        Ok(output) if output.status.success() => Ok(()),
        Ok(output) => Err(format!(
            "Lua syntax error: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        )),
        Err(e) => Err(format!("failed to run lua validator: {}", e)),
    }
}

fn run_patch(hypr: &Path, file_name: &str, json_str: &str) -> Result<(), String> {
    if !matches!(file_name, "theme" | "input" | "windows" | "env") {
        return Err(format!(
            "Archivo inválido '{}': debe ser theme, input, windows o env",
            file_name
        ));
    }
    let patch_val: Value =
        serde_json::from_str(json_str).map_err(|e| format!("JSON inválido: {}", e))?;
    let patch_obj = patch_val
        .as_object()
        .ok_or_else(|| "El JSON de patch debe ser un objeto".to_string())?;

    let def_path = hypr.join("defaults").join(format!("{}.lua", file_name));
    let local_dir = hypr.join("local");
    fs::create_dir_all(&local_dir).map_err(|e| format!("mkdir {}: {}", local_dir.display(), e))?;
    let loc_path = local_dir.join(format!("{}.local.lua", file_name));

    let def_src = fs::read_to_string(&def_path).unwrap_or_default();
    let def_json = extract_config_json(&def_src, file_name);
    let mut loc_src = fs::read_to_string(&loc_path).unwrap_or_default();

    if file_name == "env" {
        loc_src = patch_env_file(loc_src, &def_json, patch_obj);
    } else {
        let mut config_obj = patch_obj.clone();
        if let Some(anims) = config_obj.remove("__animations").and_then(|v| v.as_object().cloned()) {
            loc_src = patch_animations(loc_src, &def_src, &anims);
        }
        let mut leaves = Vec::new();
        flatten_patch_leaves(&config_obj, vec![], &mut leaves);
        for (path, new_val) in leaves {
            let is_default = lookup_json_path(&def_json, &path)
                .map_or(false, |d| json_eq(&new_val, d));
            if new_val.is_null() || is_default {
                loc_src = delete_config_path(loc_src, &path);
            } else {
                loc_src = set_config_path(&loc_src, &path, &new_val);
            }
        }
        let cleaned = collapse_blank_lines(&loc_src);
        loc_src = if cleaned.is_empty() {
            String::new()
        } else {
            format!("{}\n", cleaned)
        };
    }

    validate_lua_syntax(&loc_src)?;
    utils::atomic_write(&loc_path, &loc_src)?;
    println!(
        "{{\"ok\":true,\"file\":\"{}\",\"bytes\":{}}}",
        loc_path.display(),
        loc_src.len()
    );
    Ok(())
}

// ============================================================================
// Compactor (`compact [--dry-run]`)
// ============================================================================

fn collect_defaults_config_map(src: &str) -> HashMap<Vec<String>, LuaVal> {
    let tokens = tokenize(src);
    let stmts = scan_top_stmts(&tokens);
    let mut map = HashMap::new();
    for s in &stmts {
        if let TopStmt::HlConfig(b) = s {
            collect_entries_map(&b.entries, vec![], &mut map);
        }
    }
    map
}

fn collect_entries_map(
    entries: &[TableEntry],
    prefix: Vec<String>,
    out: &mut HashMap<Vec<String>, LuaVal>,
) {
    for e in entries {
        if let Some(k) = &e.key {
            let mut path = prefix.clone();
            path.push(k.clone());
            if let LuaVal::Table(sub) = &e.val {
                if sub.iter().any(|se| se.key.is_some()) {
                    collect_entries_map(sub, path, out);
                    continue;
                }
            }
            out.insert(path, e.val.clone());
        }
    }
}

fn compact_config_tables(mut src: String, def_map: &HashMap<Vec<String>, LuaVal>) -> String {
    loop {
        let tokens = tokenize(&src);
        let stmts = scan_top_stmts(&tokens);
        let mut changed = false;

        for s in stmts.iter().rev() {
            if let TopStmt::HlConfig(block) = s {
                let mut loc_map = HashMap::new();
                collect_entries_map(&block.entries, vec![], &mut loc_map);
                let mut to_delete: Vec<Vec<String>> = Vec::new();
                for (path, loc_val) in &loc_map {
                    if let Some(def_val) = def_map.get(path) {
                        if lua_val_eq(loc_val, def_val) {
                            to_delete.push(path.clone());
                        }
                    }
                }
                if !to_delete.is_empty() {
                    // Delete one at a time and re-loop for exact spans
                    src = delete_config_path(src, &to_delete[0]);
                    changed = true;
                    break;
                }
            }
        }

        if !changed {
            break;
        }
    }
    src
}

fn compact_file_content(loc_src: &str, def_src: &str) -> String {
    let def_tokens = tokenize(def_src);
    let def_stmts = scan_top_stmts(&def_tokens);
    let def_map = collect_defaults_config_map(def_src);

    // Build sets of default statement signatures
    let mut def_hook_norms: HashSet<Vec<String>> = HashSet::new();
    let mut def_env_norms: HashSet<Vec<String>> = HashSet::new();
    let mut def_env_vals: HashMap<String, LuaVal> = HashMap::new();
    let mut def_if_norms: HashSet<Vec<String>> = HashSet::new();
    let mut def_if_bodies: HashSet<Vec<String>> = HashSet::new();
    let mut def_local_norms: HashSet<Vec<String>> = HashSet::new();

    for s in &def_stmts {
        match s {
            TopStmt::HlHook { norm_tokens, .. } => {
                def_hook_norms.insert(norm_tokens.clone());
            }
            TopStmt::HlEnv(e) => {
                def_env_norms.insert(e.norm_tokens.clone());
                def_env_vals.insert(e.key.clone(), e.val.clone());
            }
            TopStmt::IfBlock {
                norm_tokens,
                body_norm_tokens,
                ..
            } => {
                def_if_norms.insert(norm_tokens.clone());
                if !body_norm_tokens.is_empty() {
                    def_if_bodies.insert(body_norm_tokens.clone());
                }
            }
            TopStmt::LocalDecl { norm_tokens, .. } => {
                def_local_norms.insert(norm_tokens.clone());
            }
            _ => {}
        }
    }

    // 1. Strip identical keys from hl.config({...})
    let mut out = compact_config_tables(loc_src.to_string(), &def_map);

    // 2. Strip duplicate hooks, env, and matching if-blocks
    loop {
        let tokens = tokenize(&out);
        let stmts = scan_top_stmts(&tokens);
        let mut removed = false;

        for s in stmts.iter().rev() {
            let should_remove = match s {
                TopStmt::HlHook { norm_tokens, .. } => def_hook_norms.contains(norm_tokens),
                TopStmt::HlEnv(e) => {
                    def_env_norms.contains(&e.norm_tokens)
                        || def_env_vals
                            .get(&e.key)
                            .map_or(false, |dv| lua_val_eq(&e.val, dv))
                }
                TopStmt::IfBlock {
                    norm_tokens,
                    body_norm_tokens,
                    ..
                } => {
                    def_if_norms.contains(norm_tokens)
                        || (!body_norm_tokens.is_empty() && def_if_bodies.contains(body_norm_tokens))
                }
                _ => false,
            };

            if should_remove {
                let (start, end) = s.span();
                out = remove_span_clean(&out, start, end);
                removed = true;
                break;
            }
        }

        if !removed {
            break;
        }
    }

    // 3. Iteratively strip unused local / local function declarations (e.g. load_wal, wal, active_c1, detect_gpus, gpu, home, xdg_cfg)
    loop {
        let tokens = tokenize(&out);
        let stmts = scan_top_stmts(&tokens);
        let mut removed = false;

        for (idx, s) in stmts.iter().enumerate().rev() {
            if let TopStmt::LocalDecl {
                names,
                start,
                end,
                norm_tokens,
            } = s
            {
                // Strip only if it matches a default local decl OR is known boilerplate (load_wal/detect_gpus)
                let is_boilerplate = def_local_norms.contains(norm_tokens)
                    || names.iter().any(|n| {
                        matches!(
                            n.as_str(),
                            "load_wal"
                                | "wal"
                                | "active_c1"
                                | "active_c2"
                                | "inactive_bg"
                                | "detect_gpus"
                                | "gpu"
                                | "home"
                                | "xdg_cfg"
                                | "xdg_data"
                                | "_file_exists"
                                | "_any_exists"
                                | "_merge_env_list"
                                | "has_amd_vulkan"
                                | "has_intel_vulkan"
                                | "has_nvidia_vulkan"
                                | "use_vulkan"
                        )
                    });
                if !is_boilerplate {
                    continue;
                }

                // Check if any declared name is referenced in any OTHER statement
                let mut referenced = false;
                for (other_idx, other) in stmts.iter().enumerate() {
                    if other_idx == idx {
                        continue;
                    }
                    let (os, oe) = other.span();
                    let other_toks = tokenize(&out[os..oe]);
                    for t in other_toks {
                        if let TokKind::Ident(id) = t.kind {
                            if names.contains(&id) {
                                referenced = true;
                                break;
                            }
                        }
                    }
                    if referenced {
                        break;
                    }
                }

                if !referenced {
                    out = remove_span_clean(&out, *start, *end);
                    removed = true;
                    break;
                }
            }
        }

        if !removed {
            break;
        }
    }

    // 4. Clean up orphaned boilerplate section headers if the file has nothing left or only comments
    let cleaned = collapse_blank_lines(&out);
    let remaining_tokens = tokenize(&cleaned);
    if remaining_tokens.is_empty() {
        String::new()
    } else {
        format!("{}\n", cleaned)
    }
}

fn run_compact(hypr: &Path, dry_run: bool) -> Result<(), String> {
    let files = ["theme", "input", "windows", "env"];
    let backup_dir = state_dir()?
        .join("criperto-os")
        .join("backups")
        .join("hypr-local-pre-compact");

    if !dry_run {
        fs::create_dir_all(&backup_dir)
            .map_err(|e| format!("mkdir {}: {}", backup_dir.display(), e))?;
    }

    let mut results = Vec::new();
    for f in files {
        let def_path = hypr.join("defaults").join(format!("{}.lua", f));
        let loc_path = hypr.join("local").join(format!("{}.local.lua", f));
        if !loc_path.exists() {
            continue;
        }

        let loc_src = fs::read_to_string(&loc_path)
            .map_err(|e| format!("read {}: {}", loc_path.display(), e))?;
        let def_src = fs::read_to_string(&def_path).unwrap_or_default();

        if !dry_run {
            let bak_path = backup_dir.join(format!("{}.local.lua", f));
            if !bak_path.exists() {
                fs::copy(&loc_path, &bak_path)
                    .map_err(|e| format!("backup {}: {}", bak_path.display(), e))?;
            }
        }

        let compacted = compact_file_content(&loc_src, &def_src);
        validate_lua_syntax(&compacted)?;

        if !dry_run && compacted != loc_src {
            utils::atomic_write(&loc_path, &compacted)?;
        }

        results.push(serde_json::json!({
            "file": f,
            "before_bytes": loc_src.len(),
            "after_bytes": compacted.len(),
            "changed": compacted != loc_src,
            "dry_run": dry_run,
        }));
    }

    println!(
        "{}",
        serde_json::json!({
            "ok": true,
            "dry_run": dry_run,
            "backup_dir": backup_dir.display().to_string(),
            "files": results,
        })
    );
    Ok(())
}

// ============================================================================
// CLI Entrypoint
// ============================================================================

pub fn run(args: &[String]) {
    if args.is_empty() {
        eprintln!("Uso: qs-helper hypr-config <read | patch | compact> [args...]");
        std::process::exit(1);
    }

    let hypr = match hypr_dir() {
        Ok(p) => p,
        Err(e) => {
            eprintln!("Error: {}", e);
            std::process::exit(1);
        }
    };

    let res = match args[0].as_str() {
        "read" => run_read(&hypr),
        "patch" => {
            let mut file_name: Option<String> = None;
            let mut json_str: Option<String> = None;
            let mut i = 1;
            while i < args.len() {
                match args[i].as_str() {
                    "--file" if i + 1 < args.len() => {
                        file_name = Some(args[i + 1].clone());
                        i += 2;
                    }
                    "--json" if i + 1 < args.len() => {
                        json_str = Some(args[i + 1].clone());
                        i += 2;
                    }
                    other => {
                        eprintln!("Error: argumento desconocido '{}'", other);
                        std::process::exit(1);
                    }
                }
            }
            match (file_name, json_str) {
                (Some(f), Some(j)) => run_patch(&hypr, &f, &j),
                _ => Err("Uso: qs-helper hypr-config patch --file <theme|input|windows|env> --json '<kv_patch>'".to_string()),
            }
        }
        "compact" => {
            let dry_run = args[1..].iter().any(|a| a == "--dry-run");
            run_compact(&hypr, dry_run)
        }
        other => Err(format!("Subcomando desconocido '{}'", other)),
    };

    if let Err(e) = res {
        eprintln!("Error: {}", e);
        std::process::exit(1);
    }
}

// ============================================================================
// Unit Tests
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_tokenizer_comments_and_strings() {
        let src = r#"
        -- line comment
        --[[ block
             comment with { } ]]
        hl.config({
            kb_options = "grp:win_space_toggle", -- inline comment
            escaped = "a\"b\\c\n",
            xwayland = { enabled = true, force_zero_scaling = true },
        })
        "#;
        let json = extract_config_json(src, "input");
        assert_eq!(json["kb_options"], "grp:win_space_toggle");
        assert_eq!(json["escaped"], "a\"b\\c\n");
        assert_eq!(json["xwayland"]["enabled"], true);
        assert_eq!(json["xwayland"]["force_zero_scaling"], true);
    }

    #[test]
    fn test_multiple_hl_config_blocks_merge() {
        let src = r#"
        hl.config({ general = { gaps_in = 3, border_size = 0 } })
        hl.config({ general = { gaps_in = 8 } })
        "#;
        let json = extract_config_json(src, "theme");
        assert_eq!(json["general"]["gaps_in"], 8);
        assert_eq!(json["general"]["border_size"], 0);
    }

    #[test]
    fn test_patch_sparse_and_prune_empty_parents() {
        let def_src = r#"
        hl.config({
            decoration = {
                rounding = 20,
                blur = {
                    enabled = true,
                    size = 3,
                },
            },
        })
        "#;
        let def_json = extract_config_json(def_src, "theme");
        let loc_src = "";

        // 1. Patch non-default nested value
        let patch1: Map<String, Value> =
            serde_json::from_str(r#"{"decoration":{"blur":{"size":6}}}"#).unwrap();
        let mut leaves1 = Vec::new();
        flatten_patch_leaves(&patch1, vec![], &mut leaves1);
        let mut cur = loc_src.to_string();
        for (p, v) in leaves1 {
            cur = set_config_path(&cur, &p, &v);
        }
        let parsed1 = extract_config_json(&cur, "theme");
        assert_eq!(parsed1["decoration"]["blur"]["size"], 6);

        // 2. Patch back to default (3) -> should delete key & prune empty parents & empty hl.config
        let path = vec![
            "decoration".to_string(),
            "blur".to_string(),
            "size".to_string(),
        ];
        assert!(json_eq(
            lookup_json_path(&def_json, &path).unwrap(),
            &serde_json::json!(3)
        ));
        let pruned = delete_config_path(cur, &path);
        assert!(pruned.trim().is_empty(), "expected empty, got: {}", pruned);
    }

    #[test]
    fn test_patch_preserves_comments_and_custom_rules() {
        let loc_src = "-- user comment\nhl.window_rule({ name = \"my_rule\", float = true })\n\nhl.config({\n\tgeneral = {\n\t\tgaps_in = 5,\n\t},\n})\n";
        let updated = set_config_path(
            loc_src,
            &["general".to_string(), "gaps_out".to_string()],
            &serde_json::json!(12),
        );
        assert!(updated.contains("-- user comment"));
        assert!(updated.contains("hl.window_rule"));
        let parsed = extract_config_json(&updated, "theme");
        assert_eq!(parsed["general"]["gaps_in"], 5);
        assert_eq!(parsed["general"]["gaps_out"], 12);
    }

    #[test]
    fn test_compact_strips_defaults_and_keeps_overrides() {
        let def_src = r#"
        local function load_wal()
            return {}
        end
        local wal = load_wal()
        local active_c1 = "rgb(8881FF)"
        hl.config({
            general = {
                gaps_in = 3,
                gaps_out = 10,
                col = { active_border = { colors = { active_c1 }, angle = 90 } },
            },
        })
        hl.window_rule({ name = "r1", float = false })
        "#;
        let loc_src = r#"
        local function load_wal()
            return {}
        end
        local wal = load_wal()
        local active_c1 = "rgb(8881FF)"
        -- my custom comment
        hl.config({
            general = {
                gaps_in = 3,
                gaps_out = 18,
                col = { active_border = { colors = { active_c1 }, angle = 90 } },
            },
        })
        hl.window_rule({ name = "r1", float = false })
        hl.window_rule({ name = "custom", float = true })
        "#;
        let compacted = compact_file_content(loc_src, def_src);
        assert!(!compacted.contains("load_wal"));
        assert!(!compacted.contains("gaps_in"));
        assert!(!compacted.contains("\"r1\""));
        assert!(compacted.contains("gaps_out = 18"));
        assert!(compacted.contains("-- my custom comment"));
        assert!(compacted.contains("\"custom\""));
    }

    #[test]
    fn test_env_patch_and_compact() {
        let def_src = r#"
        local home = os.getenv("HOME") or ""
        hl.env("TERMINAL", "kitty")
        hl.env("GTK_USE_PORTAL", "1")
        "#;
        let def_json = extract_config_json(def_src, "env");
        assert_eq!(def_json["TERMINAL"], "kitty");

        let loc_src = r#"
        local home = os.getenv("HOME") or ""
        hl.env("TERMINAL", "alacritty")
        hl.env("GTK_USE_PORTAL", "1")
        "#;
        let compacted = compact_file_content(loc_src, def_src);
        assert!(!compacted.contains("GTK_USE_PORTAL"));
        assert!(!compacted.contains("local home"));
        assert!(compacted.contains("alacritty"));

        // Patch TERMINAL back to default "kitty" -> should remove it
        let patch: Map<String, Value> =
            serde_json::from_str(r#"{"TERMINAL":"kitty"}"#).unwrap();
        let patched = patch_env_file(compacted, &def_json, &patch);
        assert!(patched.trim().is_empty());
    }

    #[test]
    fn test_lua_string_escaping_roundtrip() {
        let val = serde_json::json!("quote\"back\\line\n");
        let updated = set_config_path("", &["input".to_string(), "kb_variant".to_string()], &val);
        let parsed = extract_config_json(&updated, "input");
        assert_eq!(parsed["input"]["kb_variant"], "quote\"back\\line\n");
    }
}
