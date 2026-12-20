use clap::{Parser, Subcommand, ValueEnum};
use serde::Serialize;
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use wtw_core::{CompiledPack, Diagnostic, Engine, Severity};

#[derive(Parser)]
#[command(name = "wtw", version, about = "Sub-10ms local writing linter")]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand)]
enum Commands {
    /// Check files or directories for writing, grammar, and style issues
    Check {
        /// Files or directories to lint
        #[arg(required = true)]
        paths: Vec<PathBuf>,

        /// Rule packs to activate (can be repeated)
        #[arg(long = "pack", short = 'p')]
        packs: Vec<String>,

        /// Exclude the always-on 'general' base pack
        #[arg(long)]
        no_general: bool,

        /// Output format
        #[arg(long, value_enum, default_value_t = OutputFormat::Text)]
        format: OutputFormat,

        /// Minimum diagnostic severity that returns exit code 1
        #[arg(long, value_enum, default_value_t = FailOn::Warning)]
        fail_on: FailOn,
    },

    /// Inspect or validate domain rule packs
    Packs {
        #[command(subcommand)]
        action: PackAction,
    },

    /// Run a local latency benchmark against wtw-core
    Bench {
        /// Approximate number of words per test buffer
        #[arg(long, default_value_t = 1000)]
        words: usize,

        /// Number of lint iterations
        #[arg(long, default_value_t = 100)]
        iterations: usize,

        /// Rule packs to benchmark (defaults to all embedded packs)
        #[arg(long = "pack", short = 'p')]
        packs: Vec<String>,
    },
}

#[derive(Subcommand)]
enum PackAction {
    /// List available embedded rule packs
    List,
    /// Validate a TOML rule pack file
    Validate { path: PathBuf },
}

#[derive(Clone, Copy, ValueEnum)]
enum OutputFormat {
    Text,
    Json,
}

#[derive(Clone, Copy, ValueEnum)]
enum FailOn {
    Error,
    Warning,
    None,
}

#[derive(Serialize)]
struct FileCheckJson {
    path: String,
    latency_us: u64,
    word_count: usize,
    diagnostics: Vec<Diagnostic>,
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    match run(cli) {
        Ok(code) => code,
        Err(err) => {
            eprintln!("error: {err}");
            ExitCode::from(2)
        }
    }
}

fn run(cli: Cli) -> Result<ExitCode, Box<dyn std::error::Error>> {
    match cli.command {
        Commands::Check {
            paths,
            packs,
            no_general,
            format,
            fail_on,
        } => cmd_check(paths, packs, no_general, format, fail_on),
        Commands::Packs { action } => match action {
            PackAction::List => cmd_packs_list(),
            PackAction::Validate { path } => cmd_packs_validate(&path),
        },
        Commands::Bench {
            words,
            iterations,
            packs,
        } => cmd_bench(words, iterations, packs),
    }
}

fn cmd_check(
    paths: Vec<PathBuf>,
    packs: Vec<String>,
    no_general: bool,
    format: OutputFormat,
    fail_on: FailOn,
) -> Result<ExitCode, Box<dyn std::error::Error>> {
    let mut engine = Engine::new()?;
    let mut active_packs = Vec::new();
    if !no_general {
        active_packs.push("general".to_string());
    }
    for pack in packs {
        if !active_packs.contains(&pack) {
            active_packs.push(pack);
        }
    }
    let pack_refs: Vec<&str> = active_packs.iter().map(String::as_str).collect();

    let files = collect_files(&paths)?;
    let mut json_results = Vec::new();
    let mut should_fail = false;

    for file in files {
        let content = std::fs::read_to_string(&file)?;
        let result = engine.lint(&content, &pack_refs);

        for diag in &result.diagnostics {
            match (fail_on, diag.severity) {
                (FailOn::Error, Severity::Error) => should_fail = true,
                (FailOn::Warning, Severity::Error | Severity::Warning) => should_fail = true,
                _ => {}
            }
        }

        match format {
            OutputFormat::Text => {
                let lines: Vec<&str> = content.lines().collect();
                for diag in &result.diagnostics {
                    print_text_diagnostic(&file, &lines, diag);
                }
            }
            OutputFormat::Json => {
                json_results.push(FileCheckJson {
                    path: file.display().to_string(),
                    latency_us: result.latency_us,
                    word_count: result.word_count,
                    diagnostics: result.diagnostics,
                });
            }
        }
    }

    if matches!(format, OutputFormat::Json) {
        println!("{}", serde_json::to_string_pretty(&json_results)?);
    }

    Ok(if should_fail {
        ExitCode::from(1)
    } else {
        ExitCode::SUCCESS
    })
}

fn print_text_diagnostic(path: &Path, lines: &[&str], diag: &Diagnostic) {
    let line_num = diag.span.line;
    let col_num = diag.span.column;
    let sev = diag.severity.as_str();
    println!("{}:{}:{}", path.display(), line_num, col_num);
    println!("  {sev}[{}]: {}", diag.rule_id, diag.message);

    if let Some(line_text) = lines.get(line_num.saturating_sub(1)) {
        let num_str = line_num.to_string();
        let pad = " ".repeat(num_str.len());
        let caret_offset = " ".repeat(col_num.saturating_sub(1));
        let caret_len = diag.matched_text.chars().count().max(1);
        let carets = "^".repeat(caret_len);
        println!("  {num_str} | {line_text}");
        println!("  {pad} | {caret_offset}{carets}");
    }

    if let Some(replacement) = &diag.replacement {
        println!("     = help: Replace with '{replacement}'");
    } else if let Some(first_suggestion) = diag.suggestions.first() {
        println!("     = help: {first_suggestion}");
    }
    println!();
}

fn cmd_packs_list() -> Result<ExitCode, Box<dyn std::error::Error>> {
    let engine = Engine::new()?;
    for pack in engine.list_packs() {
        let base_tag = if pack.always_on { " [always-on]" } else { "" };
        println!(
            "{:<20} {:<20} ({} rules){} — {}",
            pack.id, pack.name, pack.rule_count, base_tag, pack.description
        );
    }
    Ok(ExitCode::SUCCESS)
}

fn cmd_packs_validate(path: &Path) -> Result<ExitCode, Box<dyn std::error::Error>> {
    let pack = CompiledPack::from_file(path)?;
    println!(
        "valid: pack '{}' ({}) — {} rules compiled cleanly",
        pack.id,
        pack.meta.name,
        pack.rules.len()
    );
    Ok(ExitCode::SUCCESS)
}

fn cmd_bench(
    words: usize,
    iterations: usize,
    packs: Vec<String>,
) -> Result<ExitCode, Box<dyn std::error::Error>> {
    let mut engine = Engine::new()?;
    let active_packs: Vec<String> = if packs.is_empty() {
        engine.list_packs().into_iter().map(|p| p.id).collect()
    } else {
        packs
    };
    let pack_refs: Vec<&str> = active_packs.iter().map(String::as_str).collect();

    let sentence = "To authenticate, simply pass your token in order to utilize the API. We has a very very clean endpoint that was configured by the team. ";
    let sentence_words = sentence.split_whitespace().count();
    let repeats = (words / sentence_words).max(1);
    let buffer = sentence.repeat(repeats);

    // Warmup
    let _ = engine.lint(&buffer, &pack_refs);

    let mut samples_us = Vec::with_capacity(iterations);
    let mut diag_count = 0usize;
    for _ in 0..iterations {
        let res = engine.lint(&buffer, &pack_refs);
        samples_us.push(res.latency_us);
        diag_count = res.diagnostics.len();
    }
    samples_us.sort_unstable();

    let min = samples_us.first().copied().unwrap_or(0);
    let p50 = samples_us[samples_us.len() / 2];
    let p95 = samples_us[((samples_us.len() as f64) * 0.95) as usize % samples_us.len()];
    let max = samples_us.last().copied().unwrap_or(0);

    println!(
        "wtw bench: {} words, {} packs, {} diagnostics/pass, {} iterations",
        buffer.split_whitespace().count(),
        pack_refs.len(),
        diag_count,
        iterations
    );
    println!(
        "  min: {:.2}ms | p50: {:.2}ms | p95: {:.2}ms | max: {:.2}ms",
        min as f64 / 1000.0,
        p50 as f64 / 1000.0,
        p95 as f64 / 1000.0,
        max as f64 / 1000.0
    );
    Ok(ExitCode::SUCCESS)
}

fn collect_files(paths: &[PathBuf]) -> Result<Vec<PathBuf>, std::io::Error> {
    let mut out = Vec::new();
    for path in paths {
        if path.is_dir() {
            collect_dir(path, &mut out)?;
        } else {
            out.push(path.clone());
        }
    }
    Ok(out)
}

fn collect_dir(dir: &Path, out: &mut Vec<PathBuf>) -> Result<(), std::io::Error> {
    for entry in std::fs::read_dir(dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.is_dir() {
            collect_dir(&path, out)?;
        } else if matches!(
            path.extension().and_then(|e| e.to_str()),
            Some("md" | "txt" | "markdown")
        ) {
            out.push(path);
        }
    }
    Ok(())
}
