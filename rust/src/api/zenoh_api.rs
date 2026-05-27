use std::sync::{LazyLock, Mutex};

use flutter_rust_bridge::frb;
use zenoh::handlers::RingChannel;
use zenoh::Wait;

static SESSION: LazyLock<Mutex<Option<zenoh::Session>>> = LazyLock::new(|| Mutex::new(None));

/// Connect to Zenoh. Returns status string.
#[frb(sync)]
pub fn zenoh_connect() -> String {
    let session = match zenoh::open(zenoh::Config::default()).wait() {
        Ok(s) => s,
        Err(e) => return format!("Connection failed: {e}"),
    };

    let mut guard = SESSION.lock().unwrap();
    *guard = Some(session);
    "Connected".to_string()
}

/// Disconnect from Zenoh. Returns status string.
#[frb(sync)]
pub fn zenoh_disconnect() -> String {
    let mut guard = SESSION.lock().unwrap();
    if guard.take().is_some() {
        "Disconnected".to_string()
    } else {
        "Not connected".to_string()
    }
}

/// Publish a string payload to a key expression.
#[frb(sync)]
pub fn zenoh_publish(key_expr: String, payload: String) -> String {
    let guard = SESSION.lock().unwrap();
    let Some(ref session) = *guard else {
        return "Error: Not connected".to_string();
    };

    match session.put(&key_expr, payload.clone()).wait() {
        Ok(_) => format!("Published: {payload}"),
        Err(e) => format!("Publish failed: {e}"),
    }
}

/// Subscribe to a key expression. Messages are delivered via the returned stream.
#[frb]
pub fn zenoh_subscribe(key_expr: String, sink: crate::frb_generated::StreamSink<String>) {
    let guard = SESSION.lock().unwrap();
    let Some(ref session) = *guard else {
        let _ = sink.add("Error: Not connected".to_string());
        return;
    };
    let session = session.clone();

    std::thread::spawn(move || {
        let subscriber = match session
            .declare_subscriber(&key_expr)
            .with(RingChannel::new(32))
            .wait()
        {
            Ok(sub) => sub,
            Err(e) => {
                let _ = sink.add(format!("Subscribe failed: {e}"));
                return;
            }
        };

        loop {
            match subscriber.recv() {
                Ok(sample) => {
                    let payload = match sample.payload().try_to_string() {
                        Ok(s) => s.into_owned(),
                        Err(_) => "<non-UTF8>".to_string(),
                    };
                    if sink.add(payload).is_err() {
                        break;
                    }
                }
                Err(_) => break,
            }
        }
    });
}
