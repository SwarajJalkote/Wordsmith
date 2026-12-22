class Wordsmith < Formula
  desc "Sub-10ms local deterministic writing linter CLI"
  homepage "https://github.com/swarajjalkote/Wordsmith"
  license any_of: ["MIT", "Apache-2.0"]

  depends_on "rust" => :build

  def install
    system "cargo", "install", *std_cargo_args(path: "crates/wtw-cli")
    system "cargo", "install", *std_cargo_args(path: "crates/wtw-lsp")
  end

  test do
    assert_match "General Prose", shell_output("#{bin}/wtw packs list")
  end
end
