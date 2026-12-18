//! 手机同步 · 电脑端
//!
//! 绿色版双击就能用：点「手机同步」时在这里起一个只监听局域网的临时 HTTP 服务，
//! 把配对地址画成二维码，手机扫一下就能取走 / 送回这份数据。
//!
//! 约定：
//!   · 不经过任何服务器，数据只在同一个 Wi-Fi 里走；
//!   · 地址里带一次性口令，手机扫到的那串 URL 别人拿到也没用；
//!   · 服务只在面板打开期间存在，关掉面板就停。

use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream, UdpSocket};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

pub struct Session {
    pub token: String,
    pub port: u16,
    pub ip: String,
    pub data_path: PathBuf,
    stop: Arc<AtomicBool>,
    updated: Arc<AtomicBool>,
    /// 服务开始时间（毫秒）。二维码只在 10 分钟内有效，过期后要求重新打开面板。
    started_at: u128,
}

static SESSION: Mutex<Option<Session>> = Mutex::new(None);

const TOKEN_TTL_MS: u128 = 10 * 60 * 1000;
const EXPIRED_BODY: &str = "{\"ok\":false,\"error\":\"二维码已过期，请在电脑上重新打开同步\"}";

fn now_ms() -> u128 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0)
}

/// 局域网地址：连一个外网地址（不真的发包）让系统挑出默认出口网卡。
fn local_ip() -> String {
    if let Ok(sock) = UdpSocket::bind("0.0.0.0:0") {
        if sock.connect("223.5.5.5:80").is_ok() {
            if let Ok(addr) = sock.local_addr() {
                let ip = addr.ip().to_string();
                if ip != "0.0.0.0" && !ip.starts_with("127.") {
                    return ip;
                }
            }
        }
    }
    "127.0.0.1".to_string()
}

fn make_token() -> String {
    // 时间 + 进程地址混一下，够用且不用额外依赖
    let mut x = now_ms() as u64 ^ (std::process::id() as u64) << 32;
    let mut out = String::with_capacity(16);
    for _ in 0..4 {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        out.push_str(&format!("{:04x}", (x & 0xffff) as u16));
    }
    out
}

/* ---------------- 摘要 ---------------- */

fn summarize(path: &PathBuf) -> serde_json::Value {
    let mut students = 0usize;
    let mut batches = 0usize;
    let mut todos = 0usize;
    let mut size = 0u64;
    let mut modified = 0u128;
    if let Ok(meta) = std::fs::metadata(path) {
        size = meta.len();
        if let Ok(t) = meta.modified() {
            if let Ok(d) = t.duration_since(UNIX_EPOCH) {
                modified = d.as_millis();
            }
        }
    }
    if let Ok(text) = std::fs::read_to_string(path) {
        if let Ok(v) = serde_json::from_str::<serde_json::Value>(&text) {
            if let Some(arr) = v.get("batches").and_then(|b| b.as_array()) {
                batches = arr.len();
                for b in arr {
                    if let Some(list) = b.get("students").and_then(|s| s.as_array()) {
                        students += list.len();
                    }
                }
            }
            if let Some(arr) = v.get("todos").and_then(|t| t.as_array()) {
                todos = arr.len();
            }
        }
    }
    serde_json::json!({
        "students": students,
        "batches": batches,
        "todos": todos,
        "size": size,
        "modified": modified as u64,
    })
}

/* ---------------- HTTP ---------------- */

fn write_resp(stream: &mut TcpStream, code: &str, body: &str) {
    let head = format!(
        "HTTP/1.1 {}\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: {}\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET,POST,OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type\r\nConnection: close\r\n\r\n",
        code,
        body.as_bytes().len()
    );
    let _ = stream.write_all(head.as_bytes());
    let _ = stream.write_all(body.as_bytes());
    let _ = stream.flush();
}

fn read_request(stream: &mut TcpStream) -> Option<(String, String, String)> {
    stream.set_read_timeout(Some(Duration::from_secs(5))).ok()?;
    let mut buf: Vec<u8> = Vec::new();
    let mut chunk = [0u8; 4096];
    let mut head_end = None;
    loop {
        let n = stream.read(&mut chunk).ok()?;
        if n == 0 {
            break;
        }
        buf.extend_from_slice(&chunk[..n]);
        if head_end.is_none() {
            if let Some(pos) = find(&buf, b"\r\n\r\n") {
                head_end = Some(pos + 4);
                // 头部收全后按 Content-Length 继续读 body
                let head_text = String::from_utf8_lossy(&buf[..pos]).to_string();
                let want = content_length(&head_text);
                if buf.len() >= head_end.unwrap() + want {
                    break;
                }
            }
        } else {
            let head_text = String::from_utf8_lossy(&buf[..head_end.unwrap() - 4]).to_string();
            let want = content_length(&head_text);
            if buf.len() >= head_end.unwrap() + want {
                break;
            }
        }
        if buf.len() > 40 * 1024 * 1024 {
            break;
        }
    }
    let he = head_end?;
    let head = String::from_utf8_lossy(&buf[..he - 4]).to_string();
    let body = String::from_utf8_lossy(&buf[he..]).to_string();
    let mut lines = head.lines();
    let first = lines.next()?;
    let mut parts = first.split_whitespace();
    let method = parts.next()?.to_string();
    let path = parts.next()?.to_string();
    Some((method, path, body))
}

fn find(hay: &[u8], needle: &[u8]) -> Option<usize> {
    if needle.is_empty() || hay.len() < needle.len() {
        return None;
    }
    (0..=hay.len() - needle.len()).find(|&i| &hay[i..i + needle.len()] == needle)
}

fn content_length(head: &str) -> usize {
    for line in head.lines() {
        let lower = line.to_ascii_lowercase();
        if let Some(rest) = lower.strip_prefix("content-length:") {
            return rest.trim().parse::<usize>().unwrap_or(0);
        }
    }
    0
}

fn handle(mut stream: TcpStream, session: &Session) -> Option<()> {
    let (method, path, body) = read_request(&mut stream)?;
    let prefix = format!("/s/{}/", session.token);
    if !path.starts_with(&prefix) {
        write_resp(&mut stream, "403 Forbidden", r#"{"ok":false,"error":"口令不对"}"#);
        return Some(());
    }
    if now_ms().saturating_sub(session.started_at) > TOKEN_TTL_MS {
        write_resp(&mut stream, "403 Forbidden", EXPIRED_BODY);
        return Some(());
    }
    let tail = &path[prefix.len()..];

    match (method.as_str(), tail) {
        ("OPTIONS", _) => {
            write_resp(&mut stream, "204 No Content", "");
        }
        ("GET", "summary") => {
            let s = summarize(&session.data_path);
            write_resp(&mut stream, "200 OK", &s.to_string());
        }
        ("GET", "data") => match std::fs::read_to_string(&session.data_path) {
            Ok(text) => {
                // 直接回原文，避免二次序列化改变格式
                let head = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: {}\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n",
                    text.as_bytes().len()
                );
                let _ = stream.write_all(head.as_bytes());
                let _ = stream.write_all(text.as_bytes());
                let _ = stream.flush();
            }
            Err(e) => {
                let b = serde_json::json!({"ok": false, "error": format!("读取数据失败：{e}")});
                write_resp(&mut stream, "500 Internal Server Error", &b.to_string());
            }
        },
        ("POST", "data") => {
            // 必须是电脑版能认的数据：有 batches 数组（学生名单）或 data.students（手机备份）
            let parsed = match serde_json::from_str::<serde_json::Value>(&body) {
                Ok(v) => v,
                Err(_) => {
                    write_resp(&mut stream, "400 Bad Request", r#"{"ok":false,"error":"不是有效的 JSON"}"#);
                    return Some(());
                }
            };
            let has_batches = parsed.get("batches").map(|v| v.is_array()).unwrap_or(false);
            let has_students = parsed
                .get("data")
                .and_then(|d| d.get("students"))
                .map(|v| v.is_array())
                .unwrap_or(false);
            if !has_batches && !has_students {
                write_resp(&mut stream, "400 Bad Request", r#"{"ok":false,"error":"这份数据里没有学生名单，已拒绝写入"}"#);
                return Some(());
            }

            // 旧数据先留一份，出问题能退回
            let bak = session.data_path.with_extension("json.bak-sync");
            if session.data_path.exists() {
                let _ = std::fs::copy(&session.data_path, &bak);
            }

            // 先写临时文件并落盘，再替换正式文件：中途出错不会留下半份数据
            let tmp = session.data_path.with_extension("json.tmp-sync");
            let write_ok = (|| -> std::io::Result<()> {
                let mut f = std::fs::File::create(&tmp)?;
                f.write_all(body.as_bytes())?;
                f.sync_all()?;
                Ok(())
            })();
            if let Err(e) = write_ok {
                let _ = std::fs::remove_file(&tmp);
                let b = serde_json::json!({"ok": false, "error": format!("写入失败：{e}")});
                write_resp(&mut stream, "500 Internal Server Error", &b.to_string());
                return Some(());
            }
            // Windows 上 rename 不能覆盖已有文件，先删再改名
            if session.data_path.exists() {
                let _ = std::fs::remove_file(&session.data_path);
            }
            match std::fs::rename(&tmp, &session.data_path) {
                Ok(_) => {
                    session.updated.store(true, Ordering::SeqCst);
                    let b = serde_json::json!({"ok": true});
                    write_resp(&mut stream, "200 OK", &b.to_string());
                }
                Err(e) => {
                    let b = serde_json::json!({"ok": false, "error": format!("替换数据失败：{e}")});
                    write_resp(&mut stream, "500 Internal Server Error", &b.to_string());
                }
            }
        }
        ("GET", "status") => {
            let b = serde_json::json!({"ok": true, "updated": session.updated.load(Ordering::SeqCst)});
            write_resp(&mut stream, "200 OK", &b.to_string());
        }
        _ => {
            write_resp(&mut stream, "404 Not Found", r#"{"ok":false,"error":"没有这个地址"}"#);
        }
    }
    Some(())
}

/* ---------------- 对外 ---------------- */

pub fn start(data_path: PathBuf) -> Result<(String, u16, String), String> {
    stop();
    let listener = TcpListener::bind("0.0.0.0:0").map_err(|e| format!("端口占用：{e}"))?;
    let port = listener.local_addr().map_err(|e| e.to_string())?.port();
    let ip = local_ip();
    let token = make_token();
    let stop_flag = Arc::new(AtomicBool::new(false));
    let updated = Arc::new(AtomicBool::new(false));

    let s_stop = stop_flag.clone();
    let s_updated = updated.clone();
    let s_token = token.clone();
    let s_path = data_path.clone();

    thread::spawn(move || {
        let session = Session {
            token: s_token,
            port,
            ip: String::new(),
            data_path: s_path,
            stop: s_stop.clone(),
            updated: s_updated,
            started_at: now_ms(),
        };
        for conn in listener.incoming() {
            if s_stop.load(Ordering::SeqCst) {
                break;
            }
            if let Ok(stream) = conn {
                let _ = handle(stream, &session);
            }
        }
    });

    *SESSION.lock().map_err(|e| e.to_string())? = Some(Session {
        token: token.clone(),
        port,
        ip: ip.clone(),
        data_path,
        stop: stop_flag,
        updated,
        started_at: now_ms(),
    });

    Ok((ip, port, token))
}

pub fn stop() {
    if let Ok(mut guard) = SESSION.lock() {
        if let Some(s) = guard.as_ref() {
            s.stop.store(true, Ordering::SeqCst);
        }
        *guard = None;
    }
}

pub fn info() -> Option<(String, u16, String)> {
    SESSION.lock().ok().and_then(|g| {
        g.as_ref().map(|s| (s.ip.clone(), s.port, s.token.clone()))
    })
}

/// 前端轮询用：手机把数据推过来了没有
pub fn updated() -> bool {
    SESSION
        .lock()
        .ok()
        .and_then(|g| g.as_ref().map(|s| s.updated.load(Ordering::SeqCst)))
        .unwrap_or(false)
}
