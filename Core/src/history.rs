use crate::Callback;
use serde_json::{json, Value};
use std::{
    collections::{HashMap, HashSet},
    fs,
    io::{BufRead, BufReader},
    path::{Path, PathBuf},
    sync::{Mutex, OnceLock},
};
type Cache = HashMap<PathBuf, (std::time::SystemTime, u64, Value)>;
static CACHE: OnceLock<Mutex<Cache>> = OnceLock::new();
pub fn files(dir: &Path, out: &mut HashSet<PathBuf>) {
    for e in fs::read_dir(dir).into_iter().flatten().flatten() {
        let p = e.path();
        if p.is_symlink() {
            continue;
        }
        if p.is_dir() {
            files(&p, out)
        } else if p.extension().is_some_and(|x| x == "jsonl") {
            out.insert(p);
        }
    }
}
fn parse(p: &Path) -> Option<Value> {
    let stem = p.file_stem()?.to_str()?;
    let id = if let Some(child) = stem.strip_prefix("agent-").filter(|_| {
        p.parent()
            .and_then(Path::file_name)
            .is_some_and(|s| s == "subagents")
    }) {
        format!("{}/{}", p.parent()?.parent()?.file_name()?.to_str()?, child)
    } else {
        stem.to_owned()
    };
    let mut project = String::new();
    let mut lines = vec![];
    let mut title = String::new();
    for bytes in BufReader::new(fs::File::open(p).ok()?)
        .split(b'\n')
        .map_while(Result::ok)
    {
        let Ok(v) = serde_json::from_slice::<Value>(&bytes) else {
            continue;
        };
        if let Some(t) = v["customTitle"].as_str() {
            title = t.to_owned()
        }
        if project.is_empty() {
            project = v["cwd"].as_str().unwrap_or_default().to_owned()
        }
        let role = crate::state::s(&v, "type");
        if !matches!(role, "user" | "assistant") || v["isMeta"] == true {
            continue;
        }
        let c = &v["message"]["content"];
        let body = if let Some(s) = c.as_str() {
            s.to_owned()
        } else {
            c.as_array()
                .into_iter()
                .flatten()
                .filter(|x| x["type"] == "text")
                .filter_map(|x| x["text"].as_str())
                .collect::<Vec<_>>()
                .join("\n")
        };
        if !body.trim().is_empty() {
            lines.push(json!({"author":if role=="user"{"Sen"}else{"Claude"},"body":body,"time":v["timestamp"].as_str().unwrap_or("")}))
        }
    }
    Some(json!({"id":id,"cwd":project,"title":title,"lines":lines}))
}
#[no_mangle]
pub extern "C" fn office_history(callback: Callback) {
    std::thread::spawn(move || {
        let root = crate::root().join("projects");
        let mut paths = HashSet::new();
        files(&root, &mut paths);
        let mut cache = CACHE.get_or_init(Default::default).lock().unwrap();
        cache.retain(|p, _| paths.contains(p));
        for p in paths {
            let Ok(m) = p.metadata() else { continue };
            let Ok(t) = m.modified() else { continue };
            if cache.get(&p).is_some_and(|r| r.0 == t && r.1 == m.len()) {
                continue;
            }
            if let Some(v) = parse(&p) {
                cache.insert(p, (t, m.len(), v));
            }
        }
        let mut entries = cache.values().collect::<Vec<_>>();
        entries.sort_by_key(|e| std::cmp::Reverse(e.0));
        let bytes = serde_json::to_vec(&entries.iter().map(|e| &e.2).collect::<Vec<_>>()).unwrap();
        drop(cache);
        callback(bytes.as_ptr().cast(), bytes.len())
    });
}
#[test]
fn history_text_only() {
    let p = std::env::temp_dir().join(format!("{}.jsonl", uuid::Uuid::new_v4()));
    fs::write(&p,r#"{"type":"user","message":{"content":"hello"}}
{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"private"},{"type":"text","text":"world"}]}}
{"type":"user","message":{"content":[{"type":"tool_result","content":"skip"}]}}"#).unwrap();
    let v = parse(&p).unwrap();
    assert_eq!(v["lines"].as_array().unwrap().len(), 2);
    assert_eq!(v["lines"][1]["body"], "world");
    fs::remove_file(p).unwrap()
}
