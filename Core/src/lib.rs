mod history;
mod hooks;
mod pricing;
mod report;
mod server;
mod state;
mod transcripts;
use serde_json::{json, Value};
use state::*;
use std::{
    collections::HashMap,
    ffi::{c_char, CStr},
    path::PathBuf,
    sync::{Arc, Mutex, OnceLock},
    thread,
};

type Callback = extern "C" fn(*const c_char, usize);
type Handle = Arc<Office>;
struct Office {
    store: Mutex<Store>,
    settings: PathBuf,
    callback: Callback,
    approvals: Mutex<HashMap<String, tokio::sync::oneshot::Sender<Option<Value>>>>,
}
static OFFICE: OnceLock<Handle> = OnceLock::new();
/// Claude Code's configuration directory.
fn root() -> PathBuf {
    std::env::var_os("CLAUDE_CONFIG_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| dirs::home_dir().unwrap_or_default().join(".claude"))
}
impl Office {
    fn send(&self, payload: Value) {
        let bytes = payload.to_string();
        (self.callback)(bytes.as_ptr().cast(), bytes.len());
    }
    fn settings(&self, error: Option<String>) {
        let state = hooks::state(&self.settings);
        self.send(json!({
            "installed": state == hooks::State::Current,
            "outdated": state == hooks::State::Outdated,
            "error": error,
        }));
    }
    fn refresh(&self) {
        let mut st = self.store.lock().unwrap();
        st.overlaps();
        self.send(json!({"agents": st.agents}));
    }
}
fn dispatch(app: &Handle, events: Vec<Event>, live: bool) {
    if events.is_empty() {
        return;
    }
    let mut st = app.store.lock().unwrap();
    let mut logs = vec![];
    let mut alerts = vec![];
    let mut touched = std::collections::BTreeMap::new();
    for e in events {
        let id = e.id.clone();
        let ts = e.ts;
        let before = st.agents.get(&id).map(|a| (a.status.clone(), a.stuck.clone()));
        touched
            .entry(id.clone())
            .or_insert_with(|| before.clone().unwrap_or_default().1);
        let was = before.map(|b| b.0).unwrap_or_default();
        let waits = matches!(e.kind, Kind::Wait(_)) && was != "waiting";
        let ends = matches!(e.kind, Kind::Idle(false)) && !was.is_empty();
        let label = match &e.kind {
            Kind::Tool(tool) => Some(format!("ToolStart · {tool}")),
            Kind::End if !e.parent.is_empty() => Some("SubagentStop".into()),
            Kind::Thinking if !e.parent.is_empty() && was.is_empty() => {
                Some("SubagentStart".into())
            }
            _ => None,
        };
        let Some(event) = st.apply(e) else { continue };
        if live {
            logs.push(json!({"id":id,"ts":ts,"label":label.unwrap_or(event)}))
        }
        if waits {
            alerts.push(json!({"id":id,"kind":"waiting"}));
        }
        if ends {
            let a = st.agents.get_mut(&id).unwrap();
            // The hook and the transcript both report the end of one turn.
            if !std::mem::replace(&mut a.announced, true) && a.parent.is_empty() && a.turn > 0 {
                alerts.push(json!({"id":id,"kind":"done","seconds":ts - a.turn}));
            }
        }
    }
    for id in st.overlaps() {
        alerts.push(json!({"id":id,"kind":"conflict"}));
    }
    for (id, was) in touched {
        if st.agents.get(&id).is_some_and(|a| !a.stuck.is_empty() && a.stuck != was) {
            alerts.push(json!({"id":id,"kind":"stuck"}));
        }
    }
    if !live {
        alerts.clear();
    }
    app.send(json!({"agents":st.agents,"logs":logs,"alerts":alerts}));
}
fn start(callback: Callback) -> Result<(), Box<dyn std::error::Error>> {
    let home = dirs::home_dir().ok_or("Kullanıcı klasörü bulunamadı")?;
    let cfg = home.join(".pixel-office");
    std::fs::create_dir_all(&cfg)?;
    let root = root();
    let app = Arc::new(Office {
        store: Mutex::default(),
        settings: root.join("settings.json"),
        callback,
        approvals: Mutex::default(),
    });
    OFFICE.set(app.clone()).map_err(|_| "Zaten çalışıyor")?;
    server::start(app.clone(), &cfg)?;
    app.settings(None);
    thread::spawn(move || transcripts::run(app, root));
    Ok(())
}
#[no_mangle]
pub extern "C" fn office_start(callback: Callback) {
    if let Err(e) = start(callback) {
        let bytes = json!({"error":e.to_string()}).to_string();
        callback(bytes.as_ptr().cast(), bytes.len());
    }
}
#[no_mangle]
pub extern "C" fn office_configure(on: bool) {
    if let Some(o) = OFFICE.get() {
        o.settings(hooks::change(&o.settings, on).err().map(|e| e.to_string()))
    }
}
/// Answers a pending request with a decision object. Null returns it to Claude Code's own prompt.
#[no_mangle]
pub extern "C" fn office_answer(id: *const c_char, decision: *const c_char) {
    if id.is_null() {
        return;
    }
    let key = unsafe { CStr::from_ptr(id) }.to_string_lossy();
    let decision = (!decision.is_null())
        .then(|| unsafe { CStr::from_ptr(decision) }.to_bytes())
        .and_then(|b| serde_json::from_slice::<Value>(b).ok())
        .filter(|v| matches!(s(v, "behavior"), "allow" | "deny"));
    if let Some(app) = OFFICE.get() {
        if let Some(tx) = app.approvals.lock().unwrap().remove(key.as_ref()) {
            let _ = tx.send(decision);
        }
    }
}
