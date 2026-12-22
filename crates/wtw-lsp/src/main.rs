fn main() {
    if let Err(err) = wtw_lsp::run_stdio() {
        eprintln!("wtw-lsp error: {err}");
        std::process::exit(1);
    }
}
