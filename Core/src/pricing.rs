//! Standard Claude API rates in USD per million tokens.
//! Source: https://platform.claude.com/docs/en/about-claude/pricing (December 2026).
use serde_json::Value;

/// Family, major and minor version of ids such as `claude-opus-4-8` or `claude-haiku-4-5-20251001`.
fn version(model: &str) -> Option<(&str, u32, u32)> {
    let mut parts = model
        .strip_prefix("claude-")?
        .split('[')
        .next()?
        .split('-');
    let family = parts.next()?;
    let major = parts.next()?.parse().ok()?;
    let minor = parts
        .next()
        .filter(|p| p.len() <= 2)
        .and_then(|p| p.parse().ok())
        .unwrap_or(0);
    Some((family, major, minor))
}
/// Base input rate and the cache read multiplier.
fn rate(model: &str, prompt: u64) -> Option<(f64, f64)> {
    Some(match version(model)? {
        ("fable" | "mythos", 5, 2) => (8., 0.025),
        ("fable" | "mythos", 5, 1) => (10., 0.025),
        ("fable" | "mythos", 5, 0) => (10., 0.1),
        ("opus", 5, 5 | 6) => (4., 0.05),
        ("opus", 5, 0) | ("opus", 4, 5..=8) => (5., 0.1),
        ("opus", 4, 0 | 1) => (15., 0.1),
        ("sonnet", 5, 5 | 6) => (2., 0.05),
        ("sonnet", 5, 0) => (2., 0.1),
        ("sonnet", 4, 0 | 5 | 6) => (3., 0.1),
        ("haiku", 5, 5) => (if prompt > 100_000 { 0.5 } else { 0.1 }, 0.1),
        ("haiku", 4, 5) => (1., 0.1),
        _ => return None,
    })
}
/// Context window to assume until a hook reports the real one.
pub fn window(model: &str) -> u64 {
    match version(model) {
        Some((_, major, minor)) if model.contains("[1m]") || (major, minor) >= (4, 6) => 1_000_000,
        Some(_) => 200_000,
        None => 0,
    }
}
#[derive(Clone, Copy, Default, Debug, PartialEq)]
pub struct Tokens {
    pub input: u64,
    pub output: u64,
    pub write: u64,
    pub read: u64,
    pub cost: Option<f64>,
}
impl Tokens {
    pub fn prompt(&self) -> u64 {
        self.input + self.write + self.read
    }
}
pub fn usage(model: &str, u: &Value) -> Option<Tokens> {
    if !u.is_object() || model == "<synthetic>" {
        return None;
    }
    let n = |k: &str| u[k].as_u64().unwrap_or(0);
    let mut t = Tokens {
        input: n("input_tokens"),
        output: n("output_tokens"),
        write: n("cache_creation_input_tokens"),
        read: n("cache_read_input_tokens"),
        cost: None,
    };
    let hour = u["cache_creation"]["ephemeral_1h_input_tokens"]
        .as_u64()
        .unwrap_or(0);
    // Fast mode has its own price list, so its cost is reported as unknown.
    if u["speed"] != "fast" {
        t.cost = rate(model, t.prompt()).map(|(p, cached)| {
            (t.input as f64
                + 5. * t.output as f64
                + 1.25 * t.write as f64
                + 0.75 * hour as f64
                + cached * t.read as f64)
                * p
                / 1e6
        });
    }
    Some(t)
}
#[test]
fn rates() {
    use serde_json::json;
    let u = json!({"input_tokens":100,"output_tokens":20,"cache_creation_input_tokens":40,
        "cache_read_input_tokens":50,"cache_creation":{"ephemeral_1h_input_tokens":10}});
    let cost = |m: &str| usage(m, &u).unwrap().cost;
    assert!((cost("claude-sonnet-4-6").unwrap() - 0.0007875).abs() < 1e-10);
    assert!((cost("claude-opus-5-6").unwrap() - 0.00104).abs() < 1e-10);
    assert!((cost("claude-haiku-4-5-20251001").unwrap() - 0.0002625).abs() < 1e-10);
    assert_eq!(version("claude-opus-4-20250514"), Some(("opus", 4, 0)));
    assert_eq!(cost("claude-opus-9"), None);
    assert!(usage("<synthetic>", &u).is_none());
    assert_eq!(window("claude-opus-5-6"), 1_000_000);
    assert_eq!(window("claude-haiku-4-5-20251001"), 200_000);
    assert_eq!(window("claude-sonnet-4-5[1m]"), 1_000_000);
}
