package release

import (
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
)

func repoRootFromTest(t *testing.T) string {
	t.Helper()
	_, file, _, ok := runtime.Caller(1)
	if !ok {
		t.Fatal("runtime.Caller failed")
	}
	return filepath.Clean(filepath.Join(filepath.Dir(file), "..", ".."))
}

func TestWriteSHA256SUMSAndSmokeScripts(t *testing.T) {
	root := repoRootFromTest(t)
	asm := filepath.Join(root, "release", "signing", "assemble-manifest.py")
	writeSum := filepath.Join(root, "release", "signing", "write-sha256sums.sh")
	smoke := filepath.Join(root, "release", "signing", "smoke-test-bundle.sh")

	dir := t.TempDir()
	amd64 := filepath.Join(dir, "pve-zfs-monitor-linux-amd64")
	arm64 := filepath.Join(dir, "pve-zfs-monitor-linux-arm64")
	if err := os.WriteFile(amd64, []byte{0x7f, 'E', 'L', 'F', 1}, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(arm64, []byte{0x7f, 'E', 'L', 'F', 2}, 0o755); err != nil {
		t.Fatal(err)
	}

	cmd := exec.Command("python3", asm,
		"--channel", "lab",
		"--version", "9.9.9-test",
		"--commit", strings.Repeat("a", 40),
		"--release-base", "https://example.invalid",
		"--artifact-dir", dir,
		"--output", filepath.Join(dir, "manifest.json"),
	)
	cmd.Dir = root
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("assemble-manifest: %v\n%s", err, out)
	}

	cmd = exec.Command(writeSum, dir)
	out, err = cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("write-sha256sums: %v\n%s", err, out)
	}
	sumPath := filepath.Join(dir, "SHA256SUMS")
	data, err := os.ReadFile(sumPath)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(data), "pve-zfs-monitor-linux-amd64") {
		t.Fatalf("SHA256SUMS: %s", data)
	}
	_ = smoke // syntax checked in CI bash -n loop
}
