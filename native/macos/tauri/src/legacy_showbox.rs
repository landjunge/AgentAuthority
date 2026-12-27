use std::ffi::c_void;
use std::slice;

use serde_json::Value;
use tauri::async_runtime::{self, Sender};
use tauri::ipc::Channel;
use tauri::WebviewWindow;

use crate::{is_local_renderer, MAIN_WINDOW};

const MAX_EVENT_BYTES: usize = 512 * 1024;
const TRANSFER_FAILED: &str = "Unable to read the saved Showbox";

type Callback = unsafe extern "C" fn(*mut c_void, *const u8, usize);

extern "C" {
    fn authority_legacy_showbox_read(side: i32, context: *mut c_void, callback: Callback);
}

struct Stream {
    channel: Channel<Value>,
    complete: Sender<Result<(), &'static str>>,
    failed: bool,
}

unsafe extern "C" fn forward_event(context: *mut c_void, bytes: *const u8, length: usize) {
    let context = context.cast::<Stream>();
    // The native reader owns this allocation until a terminal event and calls
    // the callback serially on the main queue. It borrows bytes for this call.
    let stream = unsafe { &mut *context };
    if bytes.is_null() || length == 0 || length > MAX_EVENT_BYTES {
        stream.failed = true;
        return;
    }
    let data = unsafe { slice::from_raw_parts(bytes, length) };
    let Ok(event) = serde_json::from_slice::<Value>(data) else {
        stream.failed = true;
        return;
    };
    let terminal = matches!(
        event["kind"].as_str(),
        Some("ready" | "absent" | "unavailable" | "failed")
    );
    if !stream.failed && stream.channel.send(event).is_err() {
        stream.failed = true;
    }
    if terminal {
        let stream = unsafe { Box::from_raw(context) };
        let result = if stream.failed {
            Err(TRANSFER_FAILED)
        } else {
            Ok(())
        };
        let _ = stream.complete.try_send(result);
    }
}

#[tauri::command]
pub(crate) async fn read_legacy_showbox(
    window: WebviewWindow,
    side: String,
    channel: Channel<Value>,
) -> Result<(), &'static str> {
    if window.label() != MAIN_WINDOW || !window.url().is_ok_and(|url| is_local_renderer(&url)) {
        return Err(TRANSFER_FAILED);
    }
    let side = match side.as_str() {
        "links" => 0,
        "rechts" => 1,
        _ => return Err(TRANSFER_FAILED),
    };
    let (complete, mut events) = async_runtime::channel(1);
    let context = Box::into_raw(Box::new(Stream {
        channel,
        complete,
        failed: false,
    }));
    // Swift checks the installed bundle and side before it accesses old data.
    // It releases the context by issuing one terminal event on every path.
    unsafe { authority_legacy_showbox_read(side, context.cast(), forward_event) };
    events.recv().await.ok_or(TRANSFER_FAILED)?
}
