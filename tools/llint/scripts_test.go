package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeTempScript(t *testing.T, name, content string) string {
	t.Helper()
	dir := filepath.Join(t.TempDir(), "testmod")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, name)
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestLintScriptFlagsCopiesOntoRoot(t *testing.T) {
	cases := []string{
		`cp -rf --remove-destination $_GLIBC_ROOT/* /`,
		`cp -rfv --remove-destination "$_PYDESTDIR"/* / &&`,
		`cp -a $DESTDIR/. /`,
		`cp -r $DESTDIR /`,
		`cp -r _pkg/lib /`,
		`cp -t / -r $DESTDIR/*`,
		`cp -r --target-directory=/ $DESTDIR/*`,
		`rsync -a $DESTDIR/ /`,
		`find . -depth -print0 | cpio -0pdmuv /`,
		`find . | cpio --pass-through --make-directories / &&`,
		`tar -C $DESTDIR -cf - . | tar -C / -xf -`,
		`tar -xf pkg.tar -C /`,
		`tar --extract --file=pkg.tar --directory=/`,
		`tar -xC / -f pkg.tar`,
		`tar xf pkg.tar -C/`,
		`then cp -rf $D/* /; fi`,
		`  ( cd _pkg && cp -a * / )`,
	}
	for _, line := range cases {
		path := writeTempScript(t, "BUILD", "prepare_install &&\n"+line+"\n")
		result := LintScript(path)
		if len(result.Reviews) != 1 {
			t.Errorf("%q: expected 1 review finding, got %d", line, len(result.Reviews))
			continue
		}
		if result.Reviews[0].Line != 2 {
			t.Errorf("%q: expected line 2, got %d", line, result.Reviews[0].Line)
		}
		if result.HasErrors() {
			t.Errorf("%q: review findings must not be errors", line)
		}
	}
}

func TestLintScriptAllowsSafeCopies(t *testing.T) {
	cases := []string{
		`cp -r usr /`,
		`cp -r usr/ /`,
		`cp -rf --remove-destination $SOURCE_DIRECTORY/__heimdest/usr / &&`,
		`cp -r build/pkg/etc /`,
		`cp -r $DESTDIR/usr/. /usr/`,
		`cp -rf --remove-destination $_DESTDIR/lib/firmware /lib/`,
		`cp foo.conf /etc/`,
		`rsync -a $DESTDIR/usr /`,
		`find . | cpio -o > ../pkg.cpio`,
		`tar -C / -cf backup.tar etc`,
		`tar -xf pkg.tar -C $DESTDIR`,
		`echo "cp -r $D/* /"`,
		`# cp -r $D/* /`,
		`install -m644 foo /usr/share/foo # cp -r $D/* /`,
	}
	for _, line := range cases {
		path := writeTempScript(t, "BUILD", line+"\n")
		if result := LintScript(path); len(result.Reviews) != 0 {
			t.Errorf("%q: expected no review finding, got %v", line, result.Reviews)
		}
	}
}

func TestLintScriptSkipsHeredocs(t *testing.T) {
	content := `cat > README.lunar << EOF
To reinstall by hand: cp -r $DESTDIR/* /
EOF
cat <<-'END'
	tar -xf pkg.tar -C /
	END
make install
`
	path := writeTempScript(t, "BUILD", content)
	if result := LintScript(path); len(result.Reviews) != 0 {
		t.Errorf("heredoc text must not be checked, got %v", result.Reviews)
	}
}

func TestLintScriptContinuationLineNumber(t *testing.T) {
	content := "make &&\n\ncp -rf \\\n   --remove-destination \\\n   $DESTDIR/* /\n"
	path := writeTempScript(t, "BUILD", content)
	result := LintScript(path)
	if len(result.Reviews) != 1 || result.Reviews[0].Line != 3 {
		t.Fatalf("expected 1 finding on line 3, got %v", result.Reviews)
	}
	got := result.Reviews[0].ReviewString()
	if !strings.HasPrefix(got, "testmod/BUILD:3: review: cp copies a tree onto /") {
		t.Errorf("unexpected format: %q", got)
	}
}

func TestScriptFilePaths(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "testmod")
	if err := os.MkdirAll(filepath.Join(dir, "BUILD.d"), 0o755); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"DETAILS", "BUILD", "BUILD.x86_64", "POST_INSTALL", "CONFIGURE"} {
		if err := os.WriteFile(filepath.Join(dir, name), nil, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	var got []string
	for _, p := range ScriptFilePaths(dir) {
		got = append(got, filepath.Base(p))
	}
	want := "BUILD BUILD.x86_64 POST_INSTALL"
	if strings.Join(got, " ") != want {
		t.Errorf("got %v, want %s", got, want)
	}
}

func TestLintResultMergeReviews(t *testing.T) {
	r1 := LintResult{}
	r2 := LintResult{Reviews: []LintError{{File: "m/BUILD", Line: 4, Message: "x"}}}
	r1.Merge(r2)
	if !r1.HasReviews() || r1.HasErrors() {
		t.Errorf("expected one review and no errors, got %+v", r1)
	}
	if got := r1.Reviews[0].ReviewString(); got != "m/BUILD:4: review: x" {
		t.Errorf("got %q", got)
	}
}
