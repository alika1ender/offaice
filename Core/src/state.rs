use crate::pricing::{self, Tokens};
use serde::Serialize;
use serde_json::Value;
use std::collections::{HashMap, HashSet, VecDeque};
/// Two sessions that edit one file within this many seconds are reported as a conflict.
const OVERLAP: i64 = 1800;
/// Identical calls, or failures in a row, before a session is reported as stuck.
const REPEATS: usize = 4;
pub fn now() -> i64 {
    chrono::Utc::now().timestamp()
}
pub fn s<'a>(v: &'a Value, k: &str) -> &'a str {
    v[k].as_str().unwrap_or_default()
}
/// The repository that contains a folder, or the folder itself.
pub fn project(cwd: &str) -> String {
    let path = std::path::Path::new(cwd);
    let home = dirs::home_dir();
    path.ancestors()
        .take_while(|p| Some(*p) != home.as_deref())
        .find(|p| p.join(".git").exists())
        .unwrap_or(path)
        .to_string_lossy()
        .into_owned()
}
/// The user's own words. Slash commands arrive wrapped in tags, and other tagged
/// messages come from Claude Code itself.
pub fn request(text: &str) -> String {
    let tag = |name: &str| {
        let start = text.find(&format!("<{name}>"))? + name.len() + 2;
        let end = text[start..].find(&format!("</{name}>"))?;
        Some(text[start..start + end].trim())
    };
    let text = text.trim();
    if !text.starts_with('<') {
        return text.into();
    }
    match tag("command-name") {
        Some(name) => format!("{name} {}", tag("command-args").unwrap_or_default())
            .trim()
            .into(),
        None => String::new(),
    }
}
fn clip(text: &str, max: usize) -> String {
    text.chars().take(max).collect()
}
#[derive(Clone, Serialize, PartialEq, Debug)]
pub struct Conflict {
    pub file: String,
    pub with: String,
}
#[derive(Clone, Default, Serialize)]
pub struct Agent {
    pub id: String,
    pub cwd: String,
    pub project: String,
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
    pub name: String,
    pub host: String,
    pub pid: u32,
    pub branch: String,
    pub model: String,
    pub effort: String,
    pub context: u64,
    pub window: u64,
    pub done: usize,
    pub todo: usize,
    pub reply: String,
    pub conflicts: Vec<Conflict>,
    /// "repeat" or "errors" while the session looks stuck.
    pub stuck: String,
    #[serde(skip)]
    pub turn: i64,
    #[serde(skip)]
    pub announced: bool,
    #[serde(skip)]
    measured: i64,
    #[serde(skip)]
    seen: HashSet<String>,
    #[serde(skip)]
    recent: VecDeque<u64>,
    #[serde(skip)]
    failures: usize,
    #[serde(skip)]
    finished: HashSet<String>,
    #[serde(skip)]
    unknown: usize,
    #[serde(skip)]
    total: f64,
    #[serde(skip)]
    usage: HashMap<String, Tokens>,
}
#[derive(Default)]
pub struct Store {
    pub agents: HashMap<String, Agent>,
    pub closed: HashSet<String>,
    edits: HashMap<String, HashMap<String, i64>>,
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
    /// `true` while background work will wake the session again.
    Idle(bool),
    End,
    Usage(String, String, Tokens),
    Host(u32, String, String),
    Meta(String, String, String, u64),
    Call(String, String, Value),
    Outcome(String, bool),
    Reply(String),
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
                        "" | "permission_prompt" | "agent_needs_input" | "elicitation_dialog"
                    ) =>
                {
                    Wait(s(v, "message").into())
                }
                "SubagentStart" if !parent.is_empty() => Thinking,
                "SubagentStop" if !parent.is_empty() => End,
                "Stop" => Idle(
                    v["background_tasks"]
                        .as_array()
                        .is_some_and(|a| !a.is_empty()),
                ),
                "SessionEnd" => End,
                _ => return vec![],
            });
            let call = s(v, "tool_use_id").to_owned();
            match name {
                "PreToolUse" => {
                    kinds.push(Call(call, s(v, "tool_name").into(), v["tool_input"].clone()))
                }
                "PostToolUse" | "PostToolUseFailure" => {
                    kinds.push(Outcome(call, name == "PostToolUseFailure"))
                }
                "Stop" => kinds.push(Reply(s(v, "last_assistant_message").into())),
                _ => {}
            }
            if name != "SubagentStop" && name != "SessionEnd" {
                kinds.push(Meta(
                    String::new(),
                    s(v, "model").into(),
                    s(&v["effort"], "level").into(),
                    v["context_window"]["context_window_size"]
                        .as_u64()
                        .unwrap_or(0),
                ));
            }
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
                        // No hook fires when the user stops a turn or declines in the terminal.
                        if a.iter()
                            .any(|x| s(x, "text").starts_with("[Request interrupted by user"))
                        {
                            kinds.push(Idle(true));
                            return events(kinds, &id, v, ts, &parent);
                        }
                        for r in a.iter().filter(|x| x["type"] == "tool_result") {
                            kinds.push(Outcome(s(r, "tool_use_id").into(), r["is_error"] == true));
                        }
                        if let Some(t) = a.iter().find(|x| x["type"] == "text") {
                            kinds.push(Prompt(s(t, "text").into()))
                        } else {
                            kinds.push(Thinking)
                        }
                    }
                }
                "assistant" => {
                    let model = s(m, "model");
                    if let Some(t) = pricing::usage(model, &m["usage"]) {
                        kinds.push(Usage(
                            if s(m, "id").is_empty() {
                                s(v, "uuid")
                            } else {
                                s(m, "id")
                            }
                            .into(),
                            model.into(),
                            t,
                        ));
                    }
                    let blocks = c.as_array().map(Vec::as_slice).unwrap_or_default();
                    let calls = blocks.iter().filter(|x| x["type"] == "tool_use");
                    for t in calls.clone() {
                        kinds.push(Call(s(t, "id").into(), s(t, "name").into(), t["input"].clone()));
                    }
                    if let Some(t) = calls.last() {
                        kinds.push(Tool(s(t, "name").into()))
                    } else if m["stop_reason"] == "end_turn" {
                        kinds.push(Idle(false))
                    } else {
                        kinds.push(Thinking)
                    }
                    if let Some(t) = blocks.iter().rev().find(|x| x["type"] == "text") {
                        kinds.push(Reply(s(t, "text").into()))
                    }
                }
                "system" if v["subtype"] == "turn_duration" => kinds.push(Idle(false)),
                _ => {}
            }
            if !kinds.is_empty() {
                kinds.push(Meta(s(v, "gitBranch").into(), String::new(), s(v, "effort").into(), 0));
            }
        }
        events(kinds, &id, v, ts, &parent)
    }
}
fn events(kinds: Vec<Kind>, id: &str, v: &Value, ts: i64, parent: &str) -> Vec<Event> {
    kinds
        .into_iter()
        .map(|kind| Event {
            id: id.into(),
            cwd: s(v, "cwd").into(),
            ts,
            kind,
            parent: parent.into(),
        })
        .collect()
}
/// Subagents share their parent's work, so they never conflict with each other.
fn root(id: &str) -> &str {
    id.split('/').next().unwrap_or(id)
}
impl Agent {
    /// Hooks and transcripts report the same call, so each call id counts once.
    fn call(&mut self, id: String, tool: &str, input: &Value) -> bool {
        if !id.is_empty() && !self.seen.insert(id) {
            return false;
        }
        let list = |v: &Value| v.as_array().map_or(0, Vec::len);
        let count = |v: &Value| {
            let done = |x: &&Value| x["status"] == "completed";
            v.as_array().map_or(0, |a| a.iter().filter(done).count())
        };
        match tool {
            "TodoWrite" => {
                self.todo = list(&input["todos"]);
                self.done = count(&input["todos"]);
            }
            "TaskCreate" => self.todo += 1,
            "TaskUpdate" if input["status"] == "completed" => self.done += 1,
            "mcp__ccd_turn__update_plan" if input["items"].is_array() => {
                self.todo = list(&input["items"]);
                self.done = count(&input["items"]);
            }
            "mcp__ccd_turn__update_plan" if input["advance"] == true => self.done += 1,
            "mcp__ccd_turn__update_plan" => self.done += list(&input["done"]),
            "mcp__ccd_turn__wrap_up" => self.done = self.todo,
            "Bash" | "Edit" | "Write" | "Read" | "Grep" | "Glob" | "WebFetch" | "WebSearch" => {
                use std::hash::{Hash, Hasher};
                let mut h = std::collections::hash_map::DefaultHasher::new();
                (tool, input.to_string()).hash(&mut h);
                self.recent.push_back(h.finish());
                if self.recent.len() > 8 {
                    self.recent.pop_front();
                }
            }
            _ => {}
        }
        self.done = self.done.min(self.todo);
        self.judge();
        true
    }
    fn outcome(&mut self, id: String, failed: bool) {
        if !id.is_empty() && !self.finished.insert(id) {
            return;
        }
        self.failures = if failed { self.failures + 1 } else { 0 };
        self.judge();
    }
    fn judge(&mut self) {
        let last = self.recent.back();
        let same = self.recent.iter().filter(|x| Some(*x) == last).count();
        self.stuck = if self.failures >= REPEATS {
            "errors"
        } else if same >= REPEATS {
            "repeat"
        } else {
            ""
        }
        .into();
    }
}
impl Store {
    /// Recomputes shared edits and returns the sessions that gained a conflict.
    pub fn overlaps(&mut self) -> Vec<String> {
        let limit = now() - OVERLAP;
        let agents = &self.agents;
        self.edits.retain(|_, by| {
            by.retain(|id, ts| *ts >= limit && agents.contains_key(id));
            !by.is_empty()
        });
        let mut found: HashMap<String, Vec<Conflict>> = HashMap::new();
        for (file, by) in &self.edits {
            for a in by.keys() {
                for b in by.keys().filter(|b| root(b) != root(a)) {
                    found.entry(a.clone()).or_default().push(Conflict {
                        file: file.clone(),
                        with: b.clone(),
                    });
                }
            }
        }
        let mut fresh = vec![];
        for (id, a) in &mut self.agents {
            let mut list = found.remove(id).unwrap_or_default();
            list.sort_by(|x, y| (&x.file, &x.with).cmp(&(&y.file, &y.with)));
            if list.iter().any(|c| !a.conflicts.contains(c)) {
                fresh.push(id.clone());
            }
            a.conflicts = list;
        }
        fresh
    }
    /// Drops sessions without a live process that have been silent for a while.
    pub fn prune(&mut self, live: &HashSet<String>) -> bool {
        let limit = now() - OVERLAP;
        let before = self.agents.len();
        self.agents
            .retain(|id, a| live.contains(root(id)) || a.updated >= limit);
        before != self.agents.len()
    }
    pub fn apply(&mut self, e: Event) -> Option<String> {
        let id = e.id;
        if matches!(e.kind, End) {
            if self.agents.get(&id).is_some_and(|a| e.ts < a.updated) {
                return None;
            }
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
        if !self.agents.contains_key(&id) {
            let seat = (0..)
                .find(|i| !self.agents.values().any(|a| a.seat == *i))
                .unwrap();
            self.agents.insert(
                id.clone(),
                Agent {
                    id: id.clone(),
                    seat,
                    start: e.ts,
                    parent: e.parent,
                    status: "idle".into(),
                    cost: Some(0.),
                    ..Default::default()
                },
            );
        }
        let a = self.agents.get_mut(&id)?;
        a.start = a.start.min(e.ts);
        match e.kind {
            Usage(key, model, t) => {
                if let Some(old) = a.usage.insert(key, t) {
                    a.input -= old.prompt();
                    a.output -= old.output;
                    a.total -= old.cost.unwrap_or_default();
                    if old.cost.is_none() {
                        a.unknown -= 1
                    }
                }
                a.input += t.prompt();
                a.output += t.output;
                a.total += t.cost.unwrap_or_default();
                if t.cost.is_none() {
                    a.unknown += 1
                }
                a.cost = (a.unknown == 0).then_some(a.total);
                if e.ts >= a.measured {
                    a.measured = e.ts;
                    a.context = t.prompt() + t.output;
                    a.window = a.window.max(pricing::window(&model));
                    a.model = model;
                }
                return Some("Usage".into());
            }
            Host(pid, name, host) => {
                (a.pid, a.name, a.host) = (pid, clip(&name, 120), host);
                return None;
            }
            Meta(branch, model, effort, window) => {
                if e.ts < a.updated {
                    return None;
                }
                for (slot, value) in [
                    (&mut a.branch, branch),
                    (&mut a.model, model),
                    (&mut a.effort, effort),
                ] {
                    if !value.is_empty() {
                        *slot = value
                    }
                }
                if window > 0 {
                    a.window = window
                }
                return None;
            }
            Call(call, tool, input) => {
                let file = ["file_path", "notebook_path"]
                    .iter()
                    .map(|k| s(&input, k))
                    .find(|p| !p.is_empty())
                    .unwrap_or_default();
                if a.call(call, &tool, &input)
                    && matches!(tool.as_str(), "Edit" | "Write" | "MultiEdit" | "NotebookEdit")
                    && !file.is_empty()
                {
                    let base = if e.cwd.is_empty() { &a.cwd } else { &e.cwd };
                    let path = std::path::Path::new(base).join(file);
                    self.edits
                        .entry(path.to_string_lossy().into_owned())
                        .or_default()
                        .insert(id, e.ts);
                }
                return None;
            }
            Outcome(call, failed) => {
                a.outcome(call, failed);
                return None;
            }
            Reply(text) => {
                if e.ts >= a.updated && !text.is_empty() {
                    a.reply = clip(&text, 1200)
                }
                return None;
            }
            _ => {}
        }
        if let Prompt(ref p) = e.kind {
            let p = request(p);
            if !p.is_empty() && (a.prompt.is_empty() || e.ts >= a.updated) {
                a.prompt = clip(&p, 800);
            }
        }
        if e.ts < a.updated {
            return None;
        }
        a.updated = e.ts;
        if !e.cwd.is_empty() && e.cwd != a.cwd {
            a.project = project(&e.cwd);
            a.cwd = e.cwd
        }
        a.message.clear();
        let (status, event) = match e.kind {
            Start => ("idle", "SessionStart"),
            Prompt(_) => {
                if a.status == "idle" {
                    a.turn = e.ts;
                    a.announced = false;
                }
                a.recent.clear();
                a.failures = 0;
                a.stuck.clear();
                ("thinking", "Prompt")
            }
            Tool(t) => {
                a.tool = t;
                ("tool", "ToolStart")
            }
            Thinking => ("thinking", "Thinking"),
            Wait(m) => {
                a.message = m;
                ("waiting", "NeedsInput")
            }
            Idle(_) => ("idle", "Stop"),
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
    feed(
        &mut store,
        json!({"hook_event_name":"SessionEnd","session_id":"team","timestamp":"2000-01-01T00:00:00Z"}),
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

#[test]
fn shared_files_and_loops() {
    use serde_json::json;
    let mut st = Store::default();
    let send = |st: &mut Store, v: Value| {
        for e in Claude::parse(&v, true) {
            st.apply(e);
        }
    };
    let edit = |id: &str, call: &str, file: &str| json!({"hook_event_name":"PreToolUse","session_id":id,"cwd":"/repo","tool_name":"Edit","tool_use_id":call,"tool_input":{"file_path":file}});
    send(&mut st, edit("a", "1", "/repo/x.rs"));
    let mut child = edit("a", "2", "x.rs");
    child["agent_id"] = json!("kid");
    send(&mut st, child);
    assert!(st.overlaps().is_empty(), "a subagent works for its parent");
    send(&mut st, edit("b", "3", "/repo/x.rs"));
    let mut fresh = st.overlaps();
    fresh.sort();
    assert_eq!(fresh, ["a", "a/kid", "b"]);
    assert_eq!(st.agents["b"].conflicts[0].file, "/repo/x.rs");
    assert!(st.overlaps().is_empty(), "each conflict is announced once");
    send(&mut st, json!({"hook_event_name":"SessionEnd","session_id":"a"}));
    st.overlaps();
    assert!(st.agents["b"].conflicts.is_empty());

    let run = |id: &str| json!({"hook_event_name":"PreToolUse","session_id":"b","tool_name":"Bash","tool_use_id":id,"tool_input":{"command":"npm test"}});
    for id in ["c1", "c1", "c1", "c1", "c2", "c3"] {
        send(&mut st, run(id));
    }
    assert_eq!(st.agents["b"].stuck, "", "a repeated report is one call");
    send(&mut st, run("c4"));
    assert_eq!(st.agents["b"].stuck, "repeat");
    send(&mut st, json!({"hook_event_name":"UserPromptSubmit","session_id":"b","prompt":"stop"}));
    assert_eq!(st.agents["b"].stuck, "");
    for i in 0..4 {
        send(&mut st, json!({"hook_event_name":"PostToolUseFailure","session_id":"b","tool_use_id":format!("f{i}")}));
    }
    assert_eq!(st.agents["b"].stuck, "errors");
}
#[test]
fn interrupted_turn() {
    use serde_json::json;
    let mut st = Store::default();
    let ask = json!({"session_id":"i","hook_event_name":"Notification","notification_type":"permission_prompt","message":"?"});
    let stop = json!({"sessionId":"i","type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user for tool use]"}]}});
    for e in Claude::parse(&ask, true) {
        st.apply(e);
    }
    assert_eq!(st.agents["i"].status, "waiting");
    for e in Claude::parse(&stop, false) {
        st.apply(e);
    }
    let a = &st.agents["i"];
    assert_eq!((a.status.as_str(), a.prompt.as_str()), ("idle", ""));
}
#[test]
fn readable_requests() {
    let goal = "<command-name>/goal</command-name>\n <command-message>goal</command-message>\n <command-args>bitir</command-args>";
    assert_eq!(request(goal), "/goal bitir");
    assert_eq!(request("<command-name>/clear</command-name>"), "/clear");
    assert_eq!(request("<task-notification>x</task-notification>"), "");
    assert_eq!(request(" a < b "), "a < b");
}
#[test]
fn progress_and_context() {
    use serde_json::json;
    let mut st = Store::default();
    let lines = [
        json!({"sessionId":"x","type":"assistant","gitBranch":"feat/a","effort":"high","message":{"id":"m","model":"claude-opus-5-6",
            "usage":{"input_tokens":10,"output_tokens":5,"cache_read_input_tokens":85},
            "content":[{"type":"text","text":"Plan"},{"type":"tool_use","id":"t","name":"TodoWrite","input":{"todos":[{"status":"completed"},{"status":"pending"}]}}]}}),
        json!({"sessionId":"x","type":"assistant","message":{"id":"s","model":"<synthetic>","stop_reason":"end_turn","usage":{"input_tokens":0,"output_tokens":0},"content":[{"type":"text","text":"Bitti"}]}}),
    ];
    for v in &lines {
        for e in Claude::parse(v, false) {
            st.apply(e);
        }
    }
    let a = &st.agents["x"];
    assert_eq!((a.done, a.todo, a.context, a.window), (1, 2, 100, 1_000_000));
    assert_eq!((a.branch.as_str(), a.effort.as_str()), ("feat/a", "high"));
    assert_eq!((a.reply.as_str(), a.status.as_str()), ("Bitti", "idle"));
    assert!(a.cost.is_some(), "synthetic messages are free");
}
