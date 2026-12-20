mod hooks;
mod state;
mod transcripts;
use axum::{
    body::Bytes,
    http::{HeaderMap, StatusCode},
    routing::post,
    Router,
};
use serde_json::json;
use state::*;
use std::{
    ffi::c_char,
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
}
static OFFICE: OnceLock<Handle> = OnceLock::new();
impl Office {
    fn send(&self, payload: serde_json::Value) {
        let bytes = payload.to_string();
        (self.callback)(bytes.as_ptr().cast(), bytes.len());
    }
    fn settings(&self, error: Option<String>) {
        self.send(json!({"installed":hooks::installed(&self.settings),"error":error}));
    }
}
fn dispatch(app: &Handle, events: Vec<Event>, live: bool) {
    if events.is_empty() {
        return;
    }
    let mut st = app.store.lock().unwrap();
    let mut logs = vec![];
    let mut alerts = vec![];
    for e in events {
        let id = e.id.clone();
        let ts = e.ts;
        let alert = live
            && matches!(e.kind, Kind::Wait(_))
            && !st.agents.get(&id).is_some_and(|a| a.status == "waiting");
        let label = match &e.kind {
            Kind::Tool(tool) => Some(format!("ToolStart · {tool}")),
            Kind::End if !e.parent.is_empty() => Some("SubagentStop".into()),
            Kind::Thinking if !e.parent.is_empty() && !st.agents.contains_key(&id) => {
                Some("SubagentStart".into())
            }
            _ => None,
        };
        if let Some(event) = st.apply(e) {
            if alert {
                alerts.push(id.clone())
            }
            if live {
                logs.push(json!({"id":id,"ts":ts,"label":label.unwrap_or(event)}))
            }
        }
    }
    app.send(json!({"agents":st.agents,"logs":logs,"alerts":alerts}));
}
fn start(callback: Callback) -> Result<(), Box<dyn std::error::Error>> {
    let home = dirs::home_dir().ok_or("Kullanıcı klasörü bulunamadı")?;
    let cfg = home.join(".pixel-office");
    std::fs::create_dir_all(&cfg)?;
    let root = std::env::var_os("CLAUDE_CONFIG_DIR")
        .map(PathBuf::from)
        .unwrap_or(home.join(".claude"));
    let app = Arc::new(Office {
        store: Mutex::new(Store::default()),
        settings: root.join("settings.json"),
        callback,
    });
    OFFICE.set(app.clone()).map_err(|_| "Zaten çalışıyor")?;
    let listener = std::net::TcpListener::bind("127.0.0.1:0")?;
    listener.set_nonblocking(true)?;
    let token = uuid::Uuid::new_v4().to_string();
    hooks::save(
        &cfg.join("endpoint"),
        format!(
            "url = \"http://{}/hook\"\nheader = \"X-Office-Token: {}\"\n",
            listener.local_addr()?,
            token
        )
        .as_bytes(),
    )?;
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?;
    app.settings(None);
    let handle = app.clone();
    thread::spawn(move || {
        runtime.block_on(async move {
            let router = Router::new().route(
                "/hook",
                post(move |h: HeaderMap, b: Bytes| async move {
                    if h.get("X-Office-Token").and_then(|x| x.to_str().ok()) != Some(&token) {
                        return StatusCode::FORBIDDEN;
                    }
                    let Ok(v) = serde_json::from_slice(&b) else {
                        return StatusCode::BAD_REQUEST;
                    };
                    dispatch(&handle, Claude::parse(&v, true), true);
                    StatusCode::NO_CONTENT
                })
                .layer(axum::extract::DefaultBodyLimit::max(16777216)),
            );
            if let Err(e) =
                axum::serve(tokio::net::TcpListener::from_std(listener).unwrap(), router).await
            {
                if let Some(o) = OFFICE.get() {
                    o.settings(Some(e.to_string()))
                }
            }
        })
    });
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
