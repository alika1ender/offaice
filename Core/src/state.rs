use serde::Serialize;
use serde_json::Value;
use std::collections::HashMap;
pub fn now() -> i64 {
    chrono::Utc::now().timestamp()
}
pub fn s<'a>(v: &'a Value, k: &str) -> &'a str {
    v[k].as_str().unwrap_or_default()
}
#[derive(Clone, Default, Serialize)]
pub struct Agent {
    pub id: String,
    pub cwd: String,
    pub seat: usize,
    pub status: String,
    pub tool: String,
    pub prompt: String,
    pub message: String,
    pub start: i64,
    pub updated: i64,
    pub input: u64,
    pub output: u64,
    pub cost: Option<f64>,
    pub parent: String,
    #[serde(skip)]
    unknown: usize,
    #[serde(skip)]
    total: f64,
    #[serde(skip)]
    usage: HashMap<String, (u64, u64, Option<f64>)>,
}
#[derive(Default)]
pub struct Store {
    pub agents: HashMap<String, Agent>,
    pub closed: std::collections::HashSet<String>,
}
pub struct Event {
    pub id: String,
    pub cwd: String,
    pub ts: i64,
    pub kind: Kind,
    pub parent: String,
}
pub enum Kind {
    Start,
    Prompt(String),
    Tool(String),
    Thinking,
    Wait(String),
    Idle,
    End,
    Usage(String, u64, u64, Option<f64>),
}
use Kind::*;
pub trait Adapter {
    fn parse(v: &Value, hook: bool) -> Vec<Event>;
}
pub struct Claude;
impl Adapter for Claude {
    fn parse(v: &Value, hook: bool) -> Vec<Event> {
        let base = s(v, if hook { "session_id" } else { "sessionId" });
        if base.is_empty() {
            return vec![];
        }
        let mut id = base.to_owned();
        let mut parent = String::new();
        let ts = chrono::DateTime::parse_from_rfc3339(s(v, "timestamp"))
            .map(|t| t.timestamp())
            .unwrap_or_else(|_| now());
        let mut kinds = vec![];
        if hook {
            let name = s(v, "hook_event_name");
            if !s(v, "agent_id").is_empty()
                && (name.starts_with("Subagent")
                    || name.contains("ToolUse")
                    || name == "Notification")
            {
                parent = id.clone();
                id = format!("{base}/{}", s(v, "agent_id"));
            }
            kinds.push(match name {
                "SessionStart" => Start,
                "UserPromptSubmit" => Prompt(s(v, "prompt").into()),
                "PreToolUse" => Tool(s(v, "tool_name").into()),
                "PostToolUse" | "PostToolUseFailure" => Thinking,
                "Notification"
                    if matches!(
                        s(v, "notification_type"),
                        "" | "permission_prompt"
                            | "idle_prompt"
                            | "agent_needs_input"
                            | "elicitation_dialog"
                    ) =>
                {
                    Wait(s(v, "message").into())
                }
                "SubagentStart" if !parent.is_empty() => Thinking,
                "SubagentStop" if !parent.is_empty() => End,
                "Stop" => Idle,
                "SessionEnd" => End,
                _ => return vec![],
            });
        } else {
            if v["isSidechain"] == true {
                return vec![];
            }
            let m = &v["message"];
            let c = &m["content"];
            match s(v, "type") {
                "user" if v["isMeta"] != true => {
                    if let Some(t) = c.as_str() {
                        kinds.push(Prompt(t.into()))
                    } else if let Some(a) = c.as_array() {
                        if let Some(t) = a.iter().find(|x| x["type"] == "text") {
                            kinds.push(Prompt(s(t, "text").into()))
                        } else {
                            kinds.push(Thinking)
                        }
                    }
                }
                "assistant" => {
                    let u = &m["usage"];
                    if u.is_object() {
                        let n = |k: &str| u[k].as_u64().unwrap_or(0);
                        let (i, o, w, r) = (
                            n("input_tokens"),
                            n("output_tokens"),
                            n("cache_creation_input_tokens"),
                            n("cache_read_input_tokens"),
                        );
                        let model = s(m, "model");
                        let rate = if model.starts_with("claude-sonnet-5") {
                            Some(2.)
                        } else if model.starts_with("claude-sonnet-4") {
                            Some(3.)
                        } else if model.starts_with("claude-haiku-4-5") {
                            Some(1.)
                        } else if model.starts_with("claude-opus-4-")
                            && matches!(model.as_bytes().get(14), Some(b'5'..=b'8'))
                        {
                            Some(5.)
                        } else {
                            None
                        };
                        let long = u["cache_creation"]["ephemeral_1h_input_tokens"]
                            .as_u64()
                            .unwrap_or(0);
                        let cost = rate.map(|p| {
                            (i as f64
                                + 5. * o as f64
                                + 1.25 * w as f64
                                + 0.75 * long as f64
                                + 0.1 * r as f64)
                                * p
                                / 1e6
                        });
                        kinds.push(Usage(
                            if s(m, "id").is_empty() {
                                s(v, "uuid")
                            } else {
                                s(m, "id")
                            }
                            .into(),
                            i + w + r,
                            o,
                            cost,
                        ));
                    }
                    if let Some(t) = c
                        .as_array()
                        .and_then(|a| a.iter().rev().find(|x| x["type"] == "tool_use"))
                    {
                        kinds.push(Tool(s(t, "name").into()))
                    } else if m["stop_reason"] == "end_turn" {
                        kinds.push(Idle)
                    } else {
                        kinds.push(Thinking)
                    }
                }
                "system" if v["subtype"] == "turn_duration" => kinds.push(Idle),
                _ => {}
            }
        }
        kinds
            .into_iter()
            .map(|kind| Event {
                id: id.clone(),
                cwd: s(v, "cwd").into(),
                ts,
                kind,
                parent: parent.clone(),
            })
            .collect()
    }
}
impl Store {
    pub fn apply(&mut self, e: Event) -> Option<String> {
        let id = e.id;
        if matches!(e.kind, End) {
            self.agents.retain(|k, a| k != &id && a.parent != id);
            self.closed.insert(id);
            return Some("SessionEnd".into());
        }
        if matches!(e.kind, Start) {
            self.closed.remove(&id);
        }
        if self.closed.contains(&id) || self.closed.contains(&e.parent) {
            return None;
        }
        let seat = (0..)
            .find(|i| !self.agents.values().any(|a| a.seat == *i))
            .unwrap();
        let a = self.agents.entry(id.clone()).or_insert_with(|| Agent {
            id,
            seat,
            start: e.ts,
            parent: e.parent,
            status: "idle".into(),
            cost: Some(0.),
            ..Default::default()
        });
        a.start = a.start.min(e.ts);
        if let Usage(key, i, o, c) = e.kind {
            if let Some((pi, po, pc)) = a.usage.insert(key, (i, o, c)) {
                a.input -= pi;
                a.output -= po;
                a.total -= pc.unwrap_or_default();
                if pc.is_none() {
                    a.unknown -= 1
                }
            }
            a.input += i;
            a.output += o;
            a.total += c.unwrap_or_default();
            if c.is_none() {
                a.unknown += 1
            }
            a.cost = (a.unknown == 0).then_some(a.total);
            return Some("Usage".into());
        }
        if let Prompt(ref p) = e.kind {
            if !p.is_empty() && (a.prompt.is_empty() || e.ts >= a.updated) {
                a.prompt = p.chars().take(800).collect();
            }
        }
        if e.ts < a.updated {
            return None;
        }
        a.updated = e.ts;
        if !e.cwd.is_empty() {
            a.cwd = e.cwd
        }
        a.message.clear();
        let (status, event) = match e.kind {
            Start => ("idle", "SessionStart"),
            Prompt(_) => ("thinking", "Prompt"),
            Tool(t) => {
                a.tool = t;
                ("tool", "ToolStart")
            }
            Thinking => ("thinking", "Thinking"),
            Wait(m) => {
                a.message = m;
                ("waiting", "NeedsInput")
            }
            Idle => ("idle", "Stop"),
            _ => unreachable!(),
        };
        a.status = status.into();
        Some(event.into())
    }
}
#[test]
fn pipeline() {
    use serde_json::json;
    let mut store = Store::default();
    let mut feed = |v: Value, h| {
        for e in Claude::parse(&v, h) {
            store.apply(e);
        }
    };
    feed(
        json!({"hook_event_name":"PreToolUse","session_id":"x","tool_name":"Read"}),
        true,
    );
    for _ in 0..2 {
        feed(
            json!({"sessionId":"x","type":"assistant","message":{"id":"m","usage":{"input_tokens":22,"output_tokens":3},"model":"claude-sonnet-4-6"}}),
            false,
        );
    }
    feed(
        json!({"session_id":"x","hook_event_name":"Notification","message":"test"}),
        true,
    );
    let a = &store.agents["x"];
    assert_eq!(a.status, "waiting");
    assert_eq!(a.tool, "Read");
    assert_eq!(a.input, 22);
    assert_eq!(a.output, 3);
    assert!(a.cost.unwrap() > 0.);
}
#[test]
fn lifecycle() {
    use serde_json::json;
    let mut store = Store::default();
    fn feed(st: &mut Store, v: Value) {
        for e in Claude::parse(&v, true) {
            st.apply(e);
        }
    }
    feed(
        &mut store,
        json!({"hook_event_name":"SessionStart","session_id":"team"}),
    );
    feed(
        &mut store,
        json!({"hook_event_name":"SubagentStart","session_id":"team","agent_id":"a"}),
    );
    assert_eq!(store.agents["team/a"].parent, "team");
    assert_ne!(store.agents["team"].seat, store.agents["team/a"].seat);
    feed(
        &mut store,
        json!({"hook_event_name":"SubagentStop","session_id":"team","agent_id":"a"}),
    );
    assert_eq!(store.agents.len(), 1);
    feed(
        &mut store,
        json!({"hook_event_name":"SessionEnd","session_id":"team"}),
    );
    assert!(store.agents.is_empty());
}
