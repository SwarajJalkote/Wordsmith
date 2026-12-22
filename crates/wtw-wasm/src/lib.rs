use wtw_core::Engine;

/// Lints `text` against `pack_ids_json` and returns the serialized `LintResult` JSON.
/// Designed for WebAssembly / browser extension integration with zero network calls.
pub fn lint_json(text: &str, pack_ids_json: &str) -> Result<String, String> {
    let mut engine = Engine::new().map_err(|e| e.to_string())?;
    let pack_ids: Vec<String> =
        serde_json::from_str(pack_ids_json).map_err(|e| format!("invalid pack IDs JSON: {e}"))?;
    let refs: Vec<&str> = pack_ids.iter().map(String::as_str).collect();
    let result = engine.lint(text, &refs);
    serde_json::to_string(&result).map_err(|e| e.to_string())
}

/// Returns metadata for all embedded rule packs as JSON.
pub fn list_packs_json() -> Result<String, String> {
    let engine = Engine::new().map_err(|e| e.to_string())?;
    serde_json::to_string(&engine.list_packs()).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wasm_wrapper_lints_and_lists_packs() {
        let packs = list_packs_json().unwrap();
        assert!(packs.contains("\"general\""));
        let res = lint_json("We has teh bug.", r#"["general"]"#).unwrap();
        assert!(res.contains("GRM-0142"));
    }
}
