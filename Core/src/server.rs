//! Loopback server for Claude Code hooks and the `pixel-office` command.
use crate::{dispatch, hooks, report, state::*, Handle, OFFICE};
use axum::{
    body::Bytes,
    extract::{DefaultBodyLimit, Query, Request, State},
    http::{HeaderMap, StatusCode},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use serde_json::{json, Value};
use std::{collections::HashMap, path::Path, thread, time::Duration};

pub fn start(app: Handle, cfg: &Path) -> Result<(), Box<dyn std::error::Error>> {
    let listener = std::net::TcpListener::bind("127.0.0.1:0")?;
    listener.set_nonblocking(true)?;
    let token = uuid::Uuid::new_v4().to_string();
    let config = format!(
        "url = \"http://{}/hook\"\nheader = \"X-Office-Token: {token}\"\n",
        listener.local_addr()?
    );
    hooks::save(&cfg.join("endpoint"), config.as_bytes())?;
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?;
    thread::spawn(move || {
        runtime.block_on(async move {
            let router = Router::new()
                .route("/hook", post(hook))
                .route("/v1/agents", get(agents))
                .route("/v1/wait", get(wait))
                .route("/v1/report", get(usage))
                .layer(DefaultBodyLimit::max(16777216))
                .layer(middleware::from_fn_with_state(token, guard))
                .with_state(app);
            let served = match tokio::net::TcpListener::from_std(listener) {
                Ok(l) => axum::serve(l, router).await,
                Err(e) => Err(e),
            };
            if let (Err(e), Some(o)) = (served, OFFICE.get()) {
                o.settings(Some(e.to_string()))
            }
        })
    });
    Ok(())
}
async fn guard(State(token): State<String>, h: HeaderMap, r: Request, next: Next) -> Response {
    if h.get("X-Office-Token").and_then(|x| x.to_str().ok()) != Some(&token) {
        return StatusCode::FORBIDDEN.into_response();
    }
    next.run(r).await
}
async fn hook(State(app): State<Handle>, body: Bytes) -> Response {
    let Ok(v) = serde_json::from_slice::<Value>(&body) else {
        return StatusCode::BAD_REQUEST.into_response();
    };
    if s(&v, "hook_event_name") == "PermissionRequest" && !s(&v, "tool_name").is_empty() {
        return permission(app, v).await;
    }
    dispatch(&app, Claude::parse(&v, true), true);
    StatusCode::NO_CONTENT.into_response()
}
struct Pending(Handle, String, String);
impl Drop for Pending {
    fn drop(&mut self) {
        self.0.approvals.lock().unwrap().remove(&self.1);
        self.0.send(json!({"expired": self.1}));
        // Answered, here or in the terminal. The next hook or transcript line refines this.
        let mut st = self.0.store.lock().unwrap();
        if let Some(a) = st.agents.get_mut(&self.2).filter(|a| a.status == "waiting") {
            a.status = "thinking".into();
            a.message.clear();
            drop(st);
            self.0.refresh();
        }
    }
}
/// Holds the hook open until the user decides. Answering in the terminal closes the connection,
/// which drops the guard and clears the request in the office.
async fn permission(app: Handle, v: Value) -> Response {
    let id = uuid::Uuid::new_v4().to_string();
    let (tx, rx) = tokio::sync::oneshot::channel();
    app.approvals.lock().unwrap().insert(id.clone(), tx);
    let _guard = Pending(app.clone(), id.clone(), s(&v, "session_id").into());
    let child = format!("{}/{}", s(&v, "session_id"), s(&v, "agent_id"));
    let known = app.store.lock().unwrap().agents.contains_key(&child);
    let session = if known { &child } else { s(&v, "session_id") };
    app.send(json!({"approval":{
        "id": id,
        "session": session,
        "folder": s(&v, "cwd"),
        "tool": s(&v, "tool_name"),
        "input": v["tool_input"].to_string(),
        "suggestions": v["permission_suggestions"].as_array().map(|_| v["permission_suggestions"].to_string()),
    }}));
    match tokio::time::timeout(Duration::from_secs(285), rx).await {
        Ok(Ok(Some(decision))) => Json(json!({"hookSpecificOutput":{
            "hookEventName":"PermissionRequest","decision":decision}}))
        .into_response(),
        _ => StatusCode::NO_CONTENT.into_response(),
    }
}
type Params = Query<HashMap<String, String>>;
fn project(a: &Agent) -> &str {
    a.project.rsplit('/').find(|p| !p.is_empty()).unwrap_or("-")
}
fn find(app: &Handle, query: &str) -> Vec<Agent> {
    let st = app.store.lock().unwrap();
    let mut list: Vec<_> = st
        .agents
        .values()
        .filter(|a| query.is_empty() || a.id.starts_with(query) || project(a) == query)
        .cloned()
        .collect();
    list.sort_by_key(|a| a.seat);
    list
}
async fn agents(State(app): State<Handle>, Query(q): Params) -> Response {
    let list = find(&app, q.get("agent").map_or("", String::as_str));
    if q.get("format").map(String::as_str) != Some("text") {
        return Json(list).into_response();
    }
    let mut out = String::new();
    for a in list {
        let mut notes = vec![];
        if a.status == "tool" {
            notes.push(a.tool.clone());
        }
        if a.todo > 0 {
            notes.push(format!("{}/{} adım", a.done, a.todo));
        }
        if a.window > 0 {
            notes.push(format!("bağlam %{}", a.context * 100 / a.window));
        }
        if !a.conflicts.is_empty() {
            notes.push("ÇAKIŞMA".into());
        }
        if !a.stuck.is_empty() {
            notes.push("DÖNGÜ".into());
        }
        let short: String = a.id.chars().take(8).collect();
        let branch = if a.branch.is_empty() { "-" } else { &a.branch };
        let notes = notes.join(" · ");
        let name = project(&a);
        out += &format!("{short}  {:<8}  {name:<24}  {branch:<20}  {notes}\n", a.status);
    }
    out.into_response()
}
/// Returns once every matching session reaches the state, or has ended.
async fn wait(State(app): State<Handle>, Query(q): Params) -> Response {
    let get = |k: &str| q.get(k).map_or("", String::as_str);
    let (agent, until) = (get("agent"), get("until"));
    if agent.is_empty() || !matches!(until, "idle" | "waiting") {
        return (StatusCode::BAD_REQUEST, "agent ve until=idle|waiting gerekli\n").into_response();
    }
    let seconds = get("timeout").parse().unwrap_or(600u64).min(86400);
    let limit = tokio::time::Instant::now() + Duration::from_secs(seconds);
    if find(&app, agent).is_empty() {
        return (StatusCode::NOT_FOUND, "Oturum bulunamadı\n").into_response();
    }
    loop {
        let list = find(&app, agent);
        if list.iter().all(|a| a.status == until) {
            let state = if list.is_empty() { "ended" } else { until };
            return format!("{state}\n").into_response();
        }
        if tokio::time::Instant::now() >= limit {
            return (StatusCode::REQUEST_TIMEOUT, "Süre doldu\n").into_response();
        }
        tokio::time::sleep(Duration::from_millis(400)).await;
    }
}
async fn usage(Query(q): Params) -> Response {
    let Ok(r) = tokio::task::spawn_blocking(|| report::build(&crate::root())).await else {
        return StatusCode::INTERNAL_SERVER_ERROR.into_response();
    };
    if q.get("format").map(String::as_str) != Some("text") {
        return Json(r).into_response();
    }
    let mut out = format!("{}\n", r.today);
    let mut projects: HashMap<&str, f64> = HashMap::new();
    for e in r.entries.iter().filter(|e| e.day == r.today) {
        *projects.entry(&e.project).or_default() += e.cost;
    }
    let mut projects: Vec<_> = projects.into_iter().collect();
    projects.sort_by(|a, b| b.1.total_cmp(&a.1));
    for (p, c) in &projects {
        out += &format!("${c:>9.2}  {p}\n");
    }
    out += &format!("${:>9.2}  toplam (API karşılığı)\n", projects.iter().map(|p| p.1).sum::<f64>());
    out.into_response()
}
