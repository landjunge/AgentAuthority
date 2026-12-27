pub(crate) fn writer_graph_delivery(bytes: &[u8]) -> Option<String> {
    let payload: serde_json::Value = serde_json::from_slice(bytes).ok()?;
    if payload["schema"] != "agent-authority-native-writer-projection-v1" {
        return None;
    }
    // Quote the entire JSON text as a JS string. Collector data is never
    // interpolated into a script as source code.
    let json = serde_json::to_string(&payload.to_string())
        .ok()?
        .replace('\u{2028}', "\\u2028")
        .replace('\u{2029}', "\\u2029");
    Some(format!(
        "globalThis.authorityDisplayNativeWriterGraph?.(JSON.parse({json}));"
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn writer_graph_is_a_single_quoted_data_message() {
        let payload = serde_json::json!({
            "schema": "agent-authority-native-writer-projection-v1",
            "graph": { "source": "quote \" and separator \u{2028} and ); alert(1); //" }
        });
        let script = writer_graph_delivery(&serde_json::to_vec(&payload).unwrap()).unwrap();
        let data = script
            .strip_prefix("globalThis.authorityDisplayNativeWriterGraph?.(JSON.parse(")
            .unwrap()
            .strip_suffix("));")
            .unwrap();
        let decoded: String = serde_json::from_str(data).unwrap();
        assert_eq!(
            serde_json::from_str::<serde_json::Value>(&decoded).unwrap(),
            payload
        );
        assert!(writer_graph_delivery(br#"{"schema":"elsewhere"}"#).is_none());
        assert!(writer_graph_delivery(b"truncated").is_none());
    }
}
