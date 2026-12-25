class Wordsmith < Formula
  desc "Sub-10ms local deterministic writing linter CLI"
  homepage "https://github.com/SwarajJalkote/Wordsmith"
  url "https://github.com/SwarajJalkote/Wordsmith/archive/refs/tags/v0.1.0.tar.gz"
  license "Apache-2.0"

  depends_on "rust" => :build

  def install
    system "cargo", "install", *std_cargo_args(path: "crates/wtw-cli")
    system "cargo", "install", *std_cargo_args(path: "crates/wtw-lsp")
  end

  test do
    assert_match "General Prose", shell_output("#{bin}/wtw packs list")
  end
end
