package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeTempDepends(t *testing.T, content string) string {
	t.Helper()
	dir := t.TempDir()
	modDir := filepath.Join(dir, "testmod")
	os.MkdirAll(modDir, 0755)
	path := filepath.Join(modDir, "DEPENDS")
	os.WriteFile(path, []byte(content), 0644)
	return path
}

func TestDependsCleanFile(t *testing.T) {
	content := `depends python
depends zlib

optional_depends curl "--with-curl" "" "for http(s) transports" y
optional_depends expat "--with-expat" "" "for WebDAV" y
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsAllFourFunctions(t *testing.T) {
	content := `depends python
optional_depends curl "--with-curl" "" "for http" y
optional_depends_requires curl curl-dev
optional_depends_one_of "TLS implementation" openssl "--with-openssl" "" gnutls "--with-gnutls" ""
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsContinuationLines(t *testing.T) {
	content := `depends python

optional_depends gnutls \
                 "--with-gnutls" \
                 "--without-gnutls" \
                 "for TLS support" y
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsIfLogic(t *testing.T) {
	content := `depends python

if [ "` + "`" + `get_module_config DOCS` + "`" + `" = "y" ]; then
  depends xmlto
fi
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected errors for if/fi logic")
	}

	foundIf := false
	foundFi := false
	for _, e := range result.Errors {
		if strings.Contains(e.Message, "'if'") {
			foundIf = true
		}
		if strings.Contains(e.Message, "'fi'") {
			foundFi = true
		}
	}
	if !foundIf {
		t.Error("expected error for 'if'")
	}
	if !foundFi {
		t.Error("expected error for 'fi'")
	}
}

func TestDependsCaseLogic(t *testing.T) {
	content := `case $FOO in
  bar) depends baz ;;
esac
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected errors for case/esac")
	}
}

func TestDependsVariableAssignment(t *testing.T) {
	content := `FOO=bar
depends python
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	foundAssign := false
	for _, e := range result.Errors {
		if strings.Contains(e.Message, "variable assignment") {
			foundAssign = true
		}
	}
	if !foundAssign {
		t.Error("expected variable assignment error")
	}
}

func TestDependsCommandSubstitution(t *testing.T) {
	content := `depends $(get_module python)
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected error for command substitution")
	}
}

func TestDependsCommandSubstitutionQuotedInDepends(t *testing.T) {
	content := `depends "$(get_module python)"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected error for command substitution in depends even when quoted")
	}
}

func TestDependsCommandSubstitutionInQuotedArgs(t *testing.T) {
	content := `optional_depends libffi \
                 "-DLLVM_ENABLE_FFI=ON -DFFI_INCLUDE_DIR=$(pkg-config --variable=includedir libffi)" \
                 "-DLLVM_ENABLE_FFI=OFF" \
                 "for high level programming support"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsCommentsIgnored(t *testing.T) {
	content := `# This is a comment
depends python
# Another comment
optional_depends curl "" "" "for curl"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsBlankLinesIgnored(t *testing.T) {
	content := `depends python

depends zlib


optional_depends curl "" "" "for curl"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsMixedValidInvalid(t *testing.T) {
	content := `depends python
if true; then
  depends bad
fi
optional_depends curl "" "" "ok"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	// Should flag "if true; then", "depends bad" is inside if so it's OK as a logical line,
	// actually "  depends bad" after joining is just "depends bad" which is valid.
	// But "if true; then" and "fi" are invalid.
	errorCount := 0
	for _, e := range result.Errors {
		errorCount++
		_ = e
	}
	if errorCount < 2 {
		t.Errorf("expected at least 2 errors (if and fi), got %d", errorCount)
	}
}

func TestDependsCorrectLineNumbers(t *testing.T) {
	content := `depends python
depends zlib
if foo; then
  depends bar
fi
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	for _, e := range result.Errors {
		if strings.Contains(e.Message, "'if'") && e.Line != 3 {
			t.Errorf("expected 'if' error on line 3, got line %d", e.Line)
		}
		if strings.Contains(e.Message, "'fi'") && e.Line != 5 {
			t.Errorf("expected 'fi' error on line 5, got line %d", e.Line)
		}
	}
}

func TestDependsNonFixable(t *testing.T) {
	content := `if true; then
  depends foo
fi
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	for _, e := range result.Errors {
		if e.Fixable {
			t.Errorf("DEPENDS errors should not be fixable: %s", e)
		}
	}
}

func TestDependsPercentAlias(t *testing.T) {
	// %OSSL is a valid argument to depends
	content := `depends %OSSL
depends zlib
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsOptionalDependsArgs(t *testing.T) {
	cases := []struct {
		name    string
		content string
		wantErr string
	}{
		{"four args", `optional_depends curl "" "" "for curl"` + "\n", ""},
		{"default y", `optional_depends curl "--with-curl" "" "for curl" y` + "\n", ""},
		{"default quoted n", `optional_depends gts "--with-gts" "--without-gts" "for 3D surface support" "n"` + "\n", ""},
		{"default empty", `optional_depends curl "" "" "for curl" ""` + "\n", ""},
		{"color variable in description", `optional_depends swig "" "--disable-swig" "for swig,${PROBLEM_COLOR} say yes${DEFAULT_COLOR}"` + "\n", ""},
		{"quoted continuation", "optional_depends devil \"--with-devil --with-devillibdir=/usr/lib/ \\\n                       --with-devilincludedir=/usr/include/IL/\" \"\" \\\n                       \"for more formats\"\n", ""},
		{"stray word (graphviz)", "optional_depends %JAVA_SDK \"--enable-java=yes\" \\\n                 \"--disable-java\" i\\\n                 \"for java bindings support\" \"n\"\n", "6 arguments"},
		{"description as default", `optional_depends foo "" "" "for foo" "yes please"` + "\n", "must be y or n"},
		{"missing quote splits description", `optional_depends foo "" "" for foo support` + "\n", "6 arguments"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			result := LintDepends(writeTempDepends(t, c.content), LintOptions{})
			if c.wantErr == "" {
				for _, e := range result.Errors {
					t.Errorf("unexpected error: %s", e)
				}
				return
			}
			found := false
			for _, e := range result.Errors {
				if strings.Contains(e.Message, c.wantErr) {
					found = true
				}
			}
			if !found {
				t.Errorf("expected an error containing %q, got %v", c.wantErr, result.Errors)
			}
		})
	}
}

func TestShellWords(t *testing.T) {
	got := shellWords(`optional_depends a "b c" '' "d \"e\"" f\ g`)
	want := []string{"optional_depends", "a", "b c", "", `d "e"`, "f g"}
	if len(got) != len(want) {
		t.Fatalf("got %q, want %q", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("word %d: got %q, want %q", i, got[i], want[i])
		}
	}
}

// dupErrors returns the duplicate findings of a lint result.
func dupErrors(r LintResult) []LintError {
	var out []LintError
	for _, e := range r.Errors {
		if strings.Contains(e.Message, "duplicate") {
			out = append(out, e)
		}
	}
	return out
}

func TestDependsDuplicates(t *testing.T) {
	cases := []struct {
		name    string
		content string
		// want lists "line:fixable" for each duplicate finding, in order.
		want []string
		// fixed is the file after --fix; empty means it must be unchanged.
		fixed string
	}{
		{
			name:    "exact depends",
			content: "depends foo\ndepends bar\ndepends foo\n",
			want:    []string{"3:true"},
			fixed:   "depends foo\ndepends bar\n",
		},
		{
			name:    "repeated three times (kwin)",
			content: "depends knighttime\ndepends kdecoration\ndepends knighttime\ndepends kdecoration\ndepends knighttime\n",
			want:    []string{"3:true", "4:true", "5:true"},
			fixed:   "depends knighttime\ndepends kdecoration\n",
		},
		{
			name:    "depends with flags",
			content: "depends foo \"--with-foo\" \"--without-foo\"\ndepends foo \"--with-foo\" \"--without-foo\"\n",
			want:    []string{"2:true"},
			fixed:   "depends foo \"--with-foo\" \"--without-foo\"\n",
		},
		{
			name: "multiline duplicate of a one-line call",
			content: "optional_depends curl \"--with-curl\" \"\" \"for curl\" y\n" +
				"depends zlib\n" +
				"optional_depends curl \\\n" +
				"                 \"--with-curl\" \\\n" +
				"                 \"\" \\\n" +
				"                 \"for curl\" y\n" +
				"depends bzip2\n",
			want:  []string{"3:true"},
			fixed: "optional_depends curl \"--with-curl\" \"\" \"for curl\" y\ndepends zlib\ndepends bzip2\n",
		},
		{
			name: "one-line duplicate of a multiline call",
			content: "optional_depends curl \\\n" +
				"                 \"--with-curl\" \"\" \\\n" +
				"                 \"for curl\"\n" +
				"optional_depends curl \"--with-curl\" \"\" \"for curl\"\n",
			want:  []string{"4:true"},
			fixed: "optional_depends curl \\\n                 \"--with-curl\" \"\" \\\n                 \"for curl\"\n",
		},
		{
			name:    "quoting and spacing do not matter",
			content: "optional_depends curl \"--with-curl\"   \"\" \"for curl\"\noptional_depends 'curl' --with-curl '' 'for curl'\n",
			want:    []string{"2:true"},
			fixed:   "optional_depends curl \"--with-curl\"   \"\" \"for curl\"\n",
		},
		{
			name:    "trailing comment does not matter",
			content: "depends foo # needed at runtime\ndepends foo\n",
			want:    []string{"2:true"},
			fixed:   "depends foo # needed at runtime\n",
		},
		{
			name:    "conflicting optional_depends (postgresql)",
			content: "optional_depends Linux-PAM \"--with-pam\" \"\" \"for user authentication\"\ndepends zlib\noptional_depends Linux-PAM \"--with-pam\" \"\" \"build with PAM support\"\n",
			want:    []string{"1:false", "3:false"},
		},
		{
			name:    "conflict blocks fixing the exact pair too",
			content: "depends foo\ndepends foo\ndepends foo \"--with-foo\" \"\"\n",
			want:    []string{"1:false", "2:false", "3:false"},
		},
		{
			name:    "differing default answer is a conflict",
			content: "optional_depends foo \"\" \"\" \"for foo\"\noptional_depends foo \"\" \"\" \"for foo\" y\n",
			want:    []string{"1:false", "2:false"},
		},
		{
			name:    "requires repeated exactly",
			content: "optional_depends_requires curl curl-dev\noptional_depends_requires curl \\\n  curl-dev\n",
			want:    []string{"2:true"},
			fixed:   "optional_depends_requires curl curl-dev\n",
		},
		{
			name:    "requires same leader, other followers",
			content: "optional_depends_requires curl curl-dev\noptional_depends_requires curl nghttp2\n",
		},
		{
			name: "one_of triplets repeated across lines",
			content: "optional_depends_one_of \"TLS\" @openssl \"--with-openssl\" \"\" gnutls \"--with-gnutls\" \"\"\n" +
				"optional_depends_one_of \"TLS\" \\\n" +
				"  @openssl \"--with-openssl\" \"\" \\\n" +
				"  gnutls   \"--with-gnutls\"  \"\"\n",
			want:  []string{"2:true"},
			fixed: "optional_depends_one_of \"TLS\" @openssl \"--with-openssl\" \"\" gnutls \"--with-gnutls\" \"\"\n",
		},
		{
			name:    "one_of same members, other flags",
			content: "optional_depends_one_of \"TLS\" openssl \"--with-openssl\" \"\" gnutls \"--with-gnutls\" \"\"\noptional_depends_one_of \"TLS\" @gnutls \"--with-gnutls\" \"\" openssl \"--with-openssl\" \"\"\n",
			want:    []string{"1:false", "2:false"},
		},
		{
			name:    "one_of other members",
			content: "optional_depends_one_of \"TLS\" openssl \"\" \"\" gnutls \"\" \"\"\noptional_depends_one_of \"TLS\" openssl \"\" \"\" mbedtls \"\" \"\"\n",
		},
		{
			name:    "not checked while bash logic remains (hexchat)",
			content: "if module_installed luajit; then\n  optional_depends lua \"-Dlua=luajit\" \"\" \"for lua\"\nelse\n  optional_depends lua \"-Dlua=lua\" \"\" \"for lua\"\nfi\ndepends foo\ndepends foo\n",
		},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			path := writeTempDepends(t, c.content)
			var got []string
			for _, e := range dupErrors(LintDepends(path, LintOptions{})) {
				got = append(got, fmt.Sprintf("%d:%t", e.Line, e.Fixable))
			}
			if strings.Join(got, " ") != strings.Join(c.want, " ") {
				t.Fatalf("duplicate findings: got %v, want %v", got, c.want)
			}

			result := LintDepends(path, LintOptions{Fix: true, Verbose: true})
			data, _ := os.ReadFile(path)
			want := c.fixed
			if want == "" {
				want = c.content
			}
			if string(data) != want {
				t.Errorf("after fix:\n%s\nwant:\n%s", data, want)
			}
			if c.fixed != "" {
				if !result.Fixed || len(result.FixedMsgs) != len(c.want) {
					t.Errorf("Fixed=%v FixedMsgs=%v", result.Fixed, result.FixedMsgs)
				}
				if left := dupErrors(result); len(left) != 0 {
					t.Errorf("duplicates left after fix: %v", left)
				}
			} else if result.Fixed {
				t.Errorf("nothing fixable, but Fixed is set")
			}
		})
	}
}

func TestShellWordsComment(t *testing.T) {
	got := shellWords(`depends foo#bar "a # b" # trailing comment`)
	want := []string{"depends", "foo#bar", "a # b"}
	if strings.Join(got, "|") != strings.Join(want, "|") {
		t.Errorf("got %q, want %q", got, want)
	}
}

func TestDependsRequiredAndOptional(t *testing.T) {
	cases := []struct {
		name    string
		content string
		want    []int // lines reported
	}{
		{"depends then optional_depends", "depends foo\ndepends bar\noptional_depends foo \"--with-foo\" \"\" \"for foo\"\n", []int{1, 3}},
		{"optional_depends then depends", "optional_depends foo \"--with-foo\" \"\" \"for foo\"\ndepends foo\n", []int{1, 2}},
		{"multiline optional_depends", "depends foo\noptional_depends foo \\\n  \"--with-foo\" \"\" \\\n  \"for foo\"\n", []int{1, 2}},
		{"alias", "depends %MYSQL\noptional_depends %MYSQL \"\" \"\" \"for mysql\"\n", []int{1, 2}},
		{"different modules", "depends foo\noptional_depends bar \"\" \"\" \"for bar\"\n", nil},
		{"one_of member", "depends foo\noptional_depends_one_of \"x\" bar \"\" \"\" foo \"\" \"\"\n", []int{1, 2}},
		{"one_of default member", "optional_depends_one_of \"x\" @foo \"\" \"\" bar \"\" \"\"\ndepends foo\n", []int{1, 2}},
		{"one_of multiline", "depends foo\noptional_depends_one_of \"x\" \\\n  bar \"\" \"\" \\\n  foo \"--foo\" \"\"\n", []int{1, 2}},
		{"one_of description is not a member", "depends foo\noptional_depends_one_of foo bar \"\" \"\" baz \"\" \"\"\n", nil},
		{"one_of flag is not a member", "depends foo\noptional_depends_one_of \"x\" bar foo \"\" baz \"\" \"\"\n", nil},
		{"one_of member also optional_depends", "optional_depends foo \"\" \"\" \"for foo\"\noptional_depends_one_of \"x\" foo \"\" \"\" bar \"\" \"\"\n", nil},
		{"both kinds of optional", "depends foo\noptional_depends foo \"\" \"\" \"for foo\"\noptional_depends_one_of \"x\" foo \"\" \"\" bar \"\" \"\"\n", []int{1, 2, 3}},
		{"not checked while bash logic remains", "if true; then\n  depends foo\nelse\n  optional_depends foo \"\" \"\" \"for foo\"\nfi\n", nil},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			path := writeTempDepends(t, c.content)
			var got []int
			for _, e := range LintDepends(path, LintOptions{}).Errors {
				if strings.Contains(e.Message, "both a required") {
					if e.Fixable {
						t.Errorf("should not be fixable: %s", e)
					}
					got = append(got, e.Line)
				}
			}
			if fmt.Sprint(got) != fmt.Sprint(c.want) {
				t.Fatalf("lines: got %v, want %v", got, c.want)
			}

			// --fix must leave the file alone.
			result := LintDepends(path, LintOptions{Fix: true})
			data, _ := os.ReadFile(path)
			if string(data) != c.content || result.Fixed {
				t.Errorf("fix changed the file (Fixed=%v):\n%s", result.Fixed, data)
			}
		})
	}
}

func TestDependsRequiredAndOptionalMessage(t *testing.T) {
	content := "depends foo\noptional_depends foo \"\" \"\" \"for foo\"\noptional_depends_one_of \"x\" foo \"\" \"\" bar \"\" \"\"\n"
	result := LintDepends(writeTempDepends(t, content), LintOptions{})
	want := "foo is both a required (depends, line 1) and an optional (optional_depends, line 2; optional_depends_one_of, line 3) dependency: keep only one"
	if len(result.Errors) == 0 || result.Errors[0].Message != want {
		t.Errorf("got %v, want %q", result.Errors, want)
	}
}

func TestDependsRequiredAndOptionalWithDuplicate(t *testing.T) {
	// The exact duplicate is fixed; the depends/optional_depends clash stays.
	content := "depends foo\ndepends foo\noptional_depends foo \"\" \"\" \"for foo\"\n"
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{Fix: true})
	data, _ := os.ReadFile(path)
	if want := "depends foo\noptional_depends foo \"\" \"\" \"for foo\"\n"; string(data) != want {
		t.Errorf("after fix:\n%s\nwant:\n%s", data, want)
	}
	if !result.Fixed || len(result.Errors) != 2 || !strings.Contains(result.Errors[0].Message, "line 1) and an optional (optional_depends, line 2)") {
		t.Errorf("Fixed=%v Errors=%v", result.Fixed, result.Errors)
	}
}
