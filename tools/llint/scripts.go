package main

import (
	"fmt"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"strings"
)

// scriptFiles are the module files that run commands on the live system
// during a build. Their FILE.$PLATFORM variants are checked too.
var scriptFiles = []string{"PRE_BUILD", "BUILD", "POST_BUILD", "POST_INSTALL"}

// heredocStart matches the start of a heredoc and captures its delimiter.
var heredocStart = regexp.MustCompile(`<<-?\s*['"]?([A-Za-z_][A-Za-z0-9_]*)['"]?`)

// rootCopyMessage explains why copying a tree onto / needs a careful review.
const rootCopyMessage = "%s copies a tree onto / (on merged /usr it fails on, or replaces, the /bin, /lib and /sbin symlinks); install it with \"install_destdir <dir>\" after prepare_install instead"

// ScriptFilePaths returns the existing script files of a module directory,
// including FILE.$PLATFORM variants.
func ScriptFilePaths(moduleDir string) []string {
	var paths []string
	for _, name := range scriptFiles {
		p := filepath.Join(moduleDir, name)
		if info, err := os.Stat(p); err == nil && !info.IsDir() {
			paths = append(paths, p)
		}
		variants, _ := filepath.Glob(p + ".*")
		for _, v := range variants {
			if info, err := os.Stat(v); err == nil && !info.IsDir() {
				paths = append(paths, v)
			}
		}
	}
	return paths
}

// LintScript checks a build script for commands that need a careful review.
// Findings are reported as reviews: they fail the lint run like errors, but
// mark a PR for a careful look rather than a mechanical fix.
func LintScript(filePath string) LintResult {
	data, err := os.ReadFile(filePath)
	if err != nil {
		return LintResult{Errors: []LintError{{File: filePath, Line: 0, Message: err.Error()}}}
	}

	file := baseFileName(filePath)
	var result LintResult

	for _, ll := range scriptLogicalLines(string(data)) {
		for _, cmd := range splitCommands(ll.text) {
			if tool := rootCopyTool(shellWords(cmd)); tool != "" {
				result.Reviews = append(result.Reviews, LintError{
					File:    file,
					Line:    ll.lineNum,
					Message: fmt.Sprintf(rootCopyMessage, tool),
				})
			}
		}
	}

	return result
}

type scriptLine struct {
	text    string
	lineNum int
}

// scriptLogicalLines joins continuation lines and drops heredoc bodies, so
// the text of a heredoc is never mistaken for a command.
func scriptLogicalLines(data string) []scriptLine {
	var lines []scriptLine
	var current strings.Builder
	startLine := 0
	heredocEnd := ""

	for i, line := range strings.Split(data, "\n") {
		if heredocEnd != "" {
			if strings.TrimLeft(line, "\t") == heredocEnd {
				heredocEnd = ""
			}
			continue
		}

		if current.Len() == 0 {
			startLine = i + 1
		}

		trimmed := strings.TrimRight(line, " \t")
		if strings.HasSuffix(trimmed, "\\") && !strings.HasSuffix(trimmed, "\\\\") {
			current.WriteString(strings.TrimSuffix(trimmed, "\\"))
			current.WriteByte(' ')
			continue
		}

		current.WriteString(line)
		text := current.String()
		current.Reset()
		lines = append(lines, scriptLine{text: text, lineNum: startLine})

		if m := heredocStart.FindStringSubmatch(stripComment(text)); m != nil {
			heredocEnd = m[1]
		}
	}

	if current.Len() > 0 {
		lines = append(lines, scriptLine{text: current.String(), lineNum: startLine})
	}
	return lines
}

// stripComment removes an unquoted comment from a line.
func stripComment(line string) string {
	var quote byte
	for i := 0; i < len(line); i++ {
		c := line[i]
		switch {
		case quote != 0:
			if c == quote {
				quote = 0
			} else if c == '\\' && quote == '"' {
				i++
			}
		case c == '\\':
			i++
		case c == '"' || c == '\'':
			quote = c
		case c == '#' && (i == 0 || line[i-1] == ' ' || line[i-1] == '\t'):
			return line[:i]
		}
	}
	return line
}

// splitCommands splits a logical line into simple commands at unquoted
// ;, &, |, ( and ), and strips the comment.
func splitCommands(line string) []string {
	line = stripComment(line)
	var cmds []string
	var cur strings.Builder
	var quote byte
	flush := func() {
		if s := strings.TrimSpace(cur.String()); s != "" {
			cmds = append(cmds, s)
		}
		cur.Reset()
	}
	for i := 0; i < len(line); i++ {
		c := line[i]
		switch {
		case quote != 0:
			if c == quote {
				quote = 0
			} else if c == '\\' && quote == '"' && i+1 < len(line) {
				cur.WriteByte(c)
				i++
				c = line[i]
			}
			cur.WriteByte(c)
		case c == '\\' && i+1 < len(line):
			cur.WriteByte(c)
			i++
			cur.WriteByte(line[i])
		case c == '"' || c == '\'':
			quote = c
			cur.WriteByte(c)
		case c == ';' || c == '&' || c == '|' || c == '(' || c == ')':
			flush()
		default:
			cur.WriteByte(c)
		}
	}
	flush()
	return cmds
}

// commandPrefixes are words that can precede the command itself.
var commandPrefixes = map[string]bool{
	"then": true, "do": true, "else": true, "elif": true, "if": true,
	"while": true, "until": true, "!": true, "{": true,
	"command": true, "exec": true, "nice": true, "time": true,
}

// isRoot reports whether a path argument names / itself.
func isRoot(arg string) bool {
	return arg != "" && path.Clean(arg) == "/"
}

// rootCopyTool returns the name of the tool when the command copies a tree
// onto /, or "".
func rootCopyTool(words []string) string {
	for len(words) > 0 && (commandPrefixes[words[0]] || isAssignment(words[0])) {
		words = words[1:]
	}
	if len(words) == 0 {
		return ""
	}

	tool := path.Base(words[0])
	args := words[1:]

	switch tool {
	case "cp", "rsync":
		var sources []string
		if dir, ok := targetDir(args); ok {
			if !isRoot(dir) {
				return ""
			}
			sources = operands(args)
		} else {
			ops := operands(args)
			if len(ops) < 2 || !isRoot(ops[len(ops)-1]) {
				return ""
			}
			sources = ops[:len(ops)-1]
		}
		for _, src := range sources {
			if riskySource(src, tool == "rsync") {
				return tool
			}
		}
	case "cpio":
		if cpioPassThrough(args) && lastOperandIsRoot(args) {
			return tool
		}
	case "tar":
		if tarExtracts(args) && tarDirIsRoot(args) {
			return tool
		}
	}
	return ""
}

func isAssignment(word string) bool {
	eq := strings.Index(word, "=")
	if eq <= 0 {
		return false
	}
	name := word[:eq]
	for i, c := range name {
		if !(c == '_' || c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || i > 0 && c >= '0' && c <= '9') {
			return false
		}
	}
	return true
}

// rootLinks are the directories that are symlinks into /usr on merged /usr.
var rootLinks = map[string]bool{"bin": true, "sbin": true, "lib": true, "lib32": true, "lib64": true}

// riskySource reports whether copying src onto / can reach the /bin, /lib
// or /sbin symlinks: its contents are unknown (a glob, ".", a variable, or
// an rsync source ending in /), or it is one of those directories.
func riskySource(src string, rsync bool) bool {
	if rsync && strings.HasSuffix(src, "/") {
		return true
	}
	base := path.Base(path.Clean(src))
	return base == "." || base == "/" || strings.ContainsAny(base, "*?[$`") || rootLinks[base]
}

// optionsWithValue are cp and rsync options whose value is the next word.
var optionsWithValue = map[string]bool{
	"-S": true, "--suffix": true, "-t": true, "--target-directory": true,
	"-e": true, "--rsh": true,
}

// operands returns the arguments that aren't options, option values or
// redirections.
func operands(args []string) []string {
	var ops []string
	for i := 0; i < len(args); i++ {
		a := args[i]
		switch {
		case optionsWithValue[a]:
			i++
		case strings.HasPrefix(a, "-"), strings.ContainsAny(a, "<>"):
		default:
			ops = append(ops, a)
		}
	}
	return ops
}

// lastOperandIsRoot reports whether the last operand is /.
func lastOperandIsRoot(args []string) bool {
	ops := operands(args)
	return len(ops) > 0 && isRoot(ops[len(ops)-1])
}

// targetDir returns the value of cp -t DIR or --target-directory=DIR.
func targetDir(args []string) (string, bool) {
	for i, a := range args {
		switch {
		case a == "-t" || a == "--target-directory":
			if i+1 < len(args) {
				return args[i+1], true
			}
		case strings.HasPrefix(a, "--target-directory="):
			return strings.TrimPrefix(a, "--target-directory="), true
		}
	}
	return "", false
}

func cpioPassThrough(args []string) bool {
	for _, a := range args {
		if a == "--pass-through" {
			return true
		}
		if len(a) > 1 && a[0] == '-' && a[1] != '-' && strings.Contains(a, "p") {
			return true
		}
	}
	return false
}

func tarExtracts(args []string) bool {
	for i, a := range args {
		if a == "--extract" || a == "--get" {
			return true
		}
		if len(a) > 1 && a[0] == '-' && a[1] != '-' && strings.Contains(a, "x") {
			return true
		}
		// old style: tar xf archive
		if i == 0 && !strings.HasPrefix(a, "-") && strings.Contains(a, "x") && !strings.Contains(a, "/") {
			return true
		}
	}
	return false
}

func tarDirIsRoot(args []string) bool {
	for i, a := range args {
		switch {
		case a == "-C" || a == "--directory":
			if i+1 < len(args) && isRoot(args[i+1]) {
				return true
			}
		case strings.HasPrefix(a, "--directory="):
			if isRoot(strings.TrimPrefix(a, "--directory=")) {
				return true
			}
		case strings.HasPrefix(a, "-C") && len(a) > 2:
			if isRoot(a[2:]) {
				return true
			}
		case len(a) > 1 && a[0] == '-' && a[1] != '-' && strings.HasSuffix(a, "C"):
			// a cluster ending in C takes the next word: tar -xC /
			if i+1 < len(args) && isRoot(args[i+1]) {
				return true
			}
		}
	}
	return false
}
