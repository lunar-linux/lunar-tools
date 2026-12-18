package main

import (
	"fmt"
	"os"
	"slices"
	"sort"
	"strings"
)

// Allowed function calls in DEPENDS files.
var allowedFunctions = []string{
	"depends",
	"optional_depends",
	"optional_depends_requires",
	"optional_depends_one_of",
}

// Disallowed bash keywords and constructs.
var disallowedKeywords = []string{
	"if", "then", "else", "elif", "fi",
	"case", "esac",
	"for", "do", "done",
	"while", "until",
	"function",
}

// dependsLine is one logical line of a DEPENDS file: physical lines joined
// across trailing-backslash continuations. lineNum and endLine are the first
// and last physical line numbers (1-based) it spans.
type dependsLine struct {
	text    string
	lineNum int
	endLine int
}

// parseDependsLines joins continuation lines (lines ending with \) into
// logical lines, keeping the physical line span of each.
func parseDependsLines(rawLines []string) []dependsLine {
	var logical []dependsLine
	var current strings.Builder
	startLine := 0

	for i, line := range rawLines {
		if current.Len() == 0 {
			startLine = i + 1
		}

		trimmed := strings.TrimRight(line, " \t")
		if strings.HasSuffix(trimmed, "\\") {
			// Continuation: strip the backslash and append
			current.WriteString(strings.TrimSuffix(trimmed, "\\"))
			current.WriteByte(' ')
		} else {
			current.WriteString(line)
			logical = append(logical, dependsLine{text: current.String(), lineNum: startLine, endLine: i + 1})
			current.Reset()
		}
	}
	// Handle unterminated continuation
	if current.Len() > 0 {
		logical = append(logical, dependsLine{text: current.String(), lineNum: startLine, endLine: len(rawLines)})
	}
	return logical
}

// LintDepends checks a DEPENDS file for disallowed constructs and duplicate
// calls, and with opts.Fix removes exact duplicates.
func LintDepends(filePath string, opts LintOptions) LintResult {
	data, err := os.ReadFile(filePath)
	if err != nil {
		return LintResult{Errors: []LintError{{File: filePath, Line: 0, Message: err.Error()}}}
	}

	file := baseFileName(filePath)
	rawLines := strings.Split(string(data), "\n")
	logical := parseDependsLines(rawLines)

	var result LintResult
	var calls []dependsCall
	hasLogic := false

	for _, ll := range logical {
		trimmed := strings.TrimSpace(ll.text)

		// Skip empty lines and comments
		if trimmed == "" || strings.HasPrefix(trimmed, "#") {
			continue
		}

		fn := matchedFunction(trimmed)
		if fn != "" {
			calls = append(calls, dependsCall{fn: fn, args: shellWords(trimmed)[1:], line: ll})
			// depends and optional_depends_requires take plain module
			// names — command substitutions are never valid there.
			// optional_depends and optional_depends_one_of accept quoted
			// flag arguments where $(…) is legitimate (e.g. pkg-config).
			hasQuotedArgs := fn == "optional_depends" || fn == "optional_depends_one_of"
			if fn == "optional_depends" {
				if msg := checkOptionalDependsArgs(trimmed); msg != "" {
					result.Errors = append(result.Errors, LintError{
						File:    file,
						Line:    ll.lineNum,
						Message: msg,
						Fixable: false,
					})
				}
			}
			if hasQuotedArgs {
				if hasUnquotedSubstitution(trimmed) {
					result.Errors = append(result.Errors, LintError{
						File:    file,
						Line:    ll.lineNum,
						Message: "disallowed bash logic: command substitution outside quoted string",
						Fixable: false,
					})
				}
			} else {
				if strings.Contains(trimmed, "$(") || strings.Contains(trimmed, "`") {
					result.Errors = append(result.Errors, LintError{
						File:    file,
						Line:    ll.lineNum,
						Message: "disallowed bash logic: command substitution in function call",
						Fixable: false,
					})
				}
			}
			continue
		}

		// Determine what kind of disallowed construct this is
		hasLogic = true
		msg := identifyViolation(trimmed)
		result.Errors = append(result.Errors, LintError{
			File:    file,
			Line:    ll.lineNum,
			Message: msg,
			Fixable: false,
		})
	}

	// With bash logic in the file the same call may sit in two branches of
	// an if/else, which is not a duplicate. Removing one would change what
	// the file does, so duplicates are only checked once the logic is gone.
	if hasLogic {
		return result
	}

	dupErrs, drop := checkDependsDuplicates(file, calls)
	dupErrs = append(dupErrs, checkRequiredAndOptional(file, calls)...)
	sort.SliceStable(dupErrs, func(i, j int) bool { return dupErrs[i].Line < dupErrs[j].Line })
	result.Errors = append(result.Errors, dupErrs...)

	if !opts.Fix || len(drop) == 0 {
		return result
	}

	removed := make(map[int]bool)
	for _, ll := range drop {
		for n := ll.lineNum; n <= ll.endLine; n++ {
			removed[n] = true
		}
	}
	kept := make([]string, 0, len(rawLines))
	for i, line := range rawLines {
		if !removed[i+1] {
			kept = append(kept, line)
		}
	}
	if err := os.WriteFile(filePath, []byte(strings.Join(kept, "\n")), 0644); err != nil {
		result.Errors = append(result.Errors, LintError{
			File: file, Line: 0, Message: fmt.Sprintf("failed to write fix: %v", err),
		})
		return result
	}

	// Re-lint the fixed file to report only what is left
	remaining := LintDepends(filePath, LintOptions{MaxLineLength: opts.MaxLineLength})
	remaining.Fixed = true
	if opts.Verbose {
		for _, e := range result.Errors {
			if e.Fixable {
				remaining.FixedMsgs = append(remaining.FixedMsgs,
					fmt.Sprintf("%s:%d: fixed: %s", e.File, e.Line, e.Message))
			}
		}
	}
	return remaining
}

// checkRequiredAndOptional reports modules given to depends and also offered
// as optional, by optional_depends or as an optional_depends_one_of member.
// lunar records one status per module and dependency, so the two fight over
// it. With optional_depends, depends always ends up owning it: run first,
// optional_depends sees the dependency is already on and records nothing; run
// after, depends replaces the record. Either way the configure flags of the
// optional_depends are never passed. With optional_depends_one_of, a member
// that is already on is picked without asking, so the choice is pointless,
// and if an earlier member is picked the required module is recorded as off.
// The author has to pick one, so this is not fixable.
func checkRequiredAndOptional(file string, calls []dependsCall) []LintError {
	type use struct {
		fn    string
		lines []int
	}
	required := make(map[string][]int)
	optional := make(map[string][]*use) // per module, in order of first use per function
	var order []string
	seen := make(map[string]bool)

	addOptional := func(mod, fn string, line int) {
		for _, u := range optional[mod] {
			if u.fn == fn {
				u.lines = append(u.lines, line)
				return
			}
		}
		optional[mod] = append(optional[mod], &use{fn: fn, lines: []int{line}})
	}
	note := func(mod string) {
		if !seen[mod] {
			seen[mod] = true
			order = append(order, mod)
		}
	}

	for _, c := range calls {
		if len(c.args) == 0 {
			continue
		}
		switch c.fn {
		case "depends":
			required[c.args[0]] = append(required[c.args[0]], c.line.lineNum)
			note(c.args[0])
		case "optional_depends":
			addOptional(c.args[0], c.fn, c.line.lineNum)
			note(c.args[0])
		case "optional_depends_one_of":
			members := make(map[string]bool)
			for i := 1; i < len(c.args); i += 3 {
				mod := strings.TrimPrefix(c.args[i], "@")
				if members[mod] {
					continue
				}
				members[mod] = true
				addOptional(mod, c.fn, c.line.lineNum)
				note(mod)
			}
		}
	}

	var errs []LintError
	for _, mod := range order {
		req, opt := required[mod], optional[mod]
		if len(req) == 0 || len(opt) == 0 {
			continue
		}
		var optDesc []string
		lines := slices.Clone(req)
		for _, u := range opt {
			optDesc = append(optDesc, fmt.Sprintf("%s, line %s", u.fn, joinInts(u.lines)))
			lines = append(lines, u.lines...)
		}
		msg := fmt.Sprintf("%s is both a required (depends, line %s) and an optional (%s) dependency: keep only one",
			mod, joinInts(req), strings.Join(optDesc, "; "))
		slices.Sort(lines)
		for _, n := range slices.Compact(lines) {
			errs = append(errs, LintError{File: file, Line: n, Message: msg, Fixable: false})
		}
	}
	return errs
}

func joinInts(ns []int) string {
	s := make([]string, len(ns))
	for i, n := range ns {
		s[i] = fmt.Sprint(n)
	}
	return strings.Join(s, ", ")
}

// dependsCall is one call to an allowed DEPENDS function, with its arguments
// split into shell words.
type dependsCall struct {
	fn   string
	args []string
	line dependsLine
}

// dependsKey returns what makes two calls the same declaration, and a label
// for messages. lunar records one status per module and dependency, so
// depends and optional_depends are keyed by the dependency;
// optional_depends_one_of by its set of members. optional_depends_requires
// calls only add followers, so two calls for one leader are both honoured and
// only a repeat of the whole call is a duplicate. ok is false for a call
// without arguments.
func dependsKey(c dependsCall) (key, label string, ok bool) {
	if len(c.args) == 0 {
		return "", "", false
	}
	switch c.fn {
	case "depends", "optional_depends":
		return c.fn + "\x00" + c.args[0], c.fn + " " + c.args[0], true
	case "optional_depends_requires":
		return c.fn + "\x00" + strings.Join(normalizedArgs(c.args), "\x00"), c.fn + " " + c.args[0], true
	case "optional_depends_one_of":
		var members []string
		for i := 1; i < len(c.args); i += 3 {
			members = append(members, strings.TrimPrefix(c.args[i], "@"))
		}
		sort.Strings(members)
		return c.fn + "\x00" + strings.Join(members, "\x00"), c.fn + " (" + strings.Join(members, ", ") + ")", true
	}
	return "", "", false
}

// normalizedArgs collapses runs of whitespace inside each argument, so a
// quoted flag string wrapped across lines compares equal to the same string
// written on one line.
func normalizedArgs(args []string) []string {
	out := make([]string, len(args))
	for i, a := range args {
		out[i] = strings.Join(strings.Fields(a), " ")
	}
	return out
}

// checkDependsDuplicates reports calls that declare the same dependency more
// than once. When every occurrence has the same arguments the later ones are
// fixable and returned in drop; when the arguments differ every occurrence is
// reported and nothing is dropped, since only the author knows which is right.
func checkDependsDuplicates(file string, calls []dependsCall) (errs []LintError, drop []dependsLine) {
	type group struct {
		label string
		calls []dependsCall
	}
	groups := make(map[string]*group)
	var order []string
	for _, c := range calls {
		key, label, ok := dependsKey(c)
		if !ok {
			continue
		}
		g, seen := groups[key]
		if !seen {
			g = &group{label: label}
			groups[key] = g
			order = append(order, key)
		}
		g.calls = append(g.calls, c)
	}

	for _, key := range order {
		g := groups[key]
		if len(g.calls) < 2 {
			continue
		}
		first := normalizedArgs(g.calls[0].args)
		allSame := true
		for _, c := range g.calls[1:] {
			if !slices.Equal(normalizedArgs(c.args), first) {
				allSame = false
				break
			}
		}
		if allSame {
			for _, c := range g.calls[1:] {
				errs = append(errs, LintError{
					File:    file,
					Line:    c.line.lineNum,
					Message: fmt.Sprintf("duplicate %s (same arguments as line %d)", g.label, g.calls[0].line.lineNum),
					Fixable: true,
				})
				drop = append(drop, c.line)
			}
			continue
		}
		var lineNums []string
		for _, c := range g.calls {
			lineNums = append(lineNums, fmt.Sprint(c.line.lineNum))
		}
		for _, c := range g.calls {
			errs = append(errs, LintError{
				File:    file,
				Line:    c.line.lineNum,
				Message: fmt.Sprintf("conflicting duplicate %s (lines %s have different arguments)", g.label, strings.Join(lineNums, ", ")),
				Fixable: false,
			})
		}
	}
	return errs, drop
}

// matchedFunction returns the name of the allowed function call that the line
// starts with, or "" if the line does not match any allowed function.
func matchedFunction(line string) string {
	for _, fn := range allowedFunctions {
		if line == fn || strings.HasPrefix(line, fn+" ") || strings.HasPrefix(line, fn+"\t") {
			return fn
		}
	}
	return ""
}

// checkOptionalDependsArgs checks the argument count and the default answer
// of an optional_depends call: module, enable opts, disable opts, description
// and an optional default (y or n). lunar passes the 5th argument to query()
// as the default answer, and query() only accepts y or n. A stray word shifts
// the description into that slot (graphviz once had `"--disable-java" i\`),
// and without a terminal lin then asks the same question forever.
func checkOptionalDependsArgs(line string) string {
	args := shellWords(line)[1:]
	if len(args) > 5 {
		return fmt.Sprintf("optional_depends has %d arguments, at most 5 allowed (module, enable opts, disable opts, description, default): look for a stray word or a missing quote", len(args))
	}
	if len(args) == 5 {
		switch args[4] {
		case "y", "n", "Y", "N", "":
		default:
			return fmt.Sprintf("optional_depends default answer (5th argument) must be y or n, got %q", args[4])
		}
	}
	return ""
}

// shellWords splits a logical DEPENDS line into words the way bash does for
// these simple calls: whitespace separates words, double and single quotes
// group, and a backslash escapes the next character. Variables are not
// expanded, so "${PROBLEM_COLOR}" stays part of its word. An unquoted word
// starting with # begins a comment that runs to the end of the line.
func shellWords(line string) []string {
	var words []string
	var cur strings.Builder
	inWord := false
	var quote byte
	for i := 0; i < len(line); i++ {
		c := line[i]
		switch {
		case quote != 0:
			if c == quote {
				quote = 0
			} else if c == '\\' && quote == '"' && i+1 < len(line) {
				i++
				cur.WriteByte(line[i])
			} else {
				cur.WriteByte(c)
			}
		case c == '#' && !inWord:
			// An unquoted # at the start of a word begins a comment.
			i = len(line)
		case c == '"' || c == '\'':
			quote = c
			inWord = true
		case c == '\\' && i+1 < len(line):
			i++
			cur.WriteByte(line[i])
			inWord = true
		case c == ' ' || c == '\t':
			if inWord {
				words = append(words, cur.String())
				cur.Reset()
				inWord = false
			}
		default:
			cur.WriteByte(c)
			inWord = true
		}
	}
	if inWord {
		words = append(words, cur.String())
	}
	return words
}

// hasUnquotedSubstitution reports whether line contains $( or ` outside of
// double-quoted strings.  Single quotes are not tracked because DEPENDS
// arguments use double quotes exclusively.
func hasUnquotedSubstitution(line string) bool {
	inQuote := false
	for i := 0; i < len(line); i++ {
		switch line[i] {
		case '"':
			inQuote = !inQuote
		case '$':
			if !inQuote && i+1 < len(line) && line[i+1] == '(' {
				return true
			}
		case '`':
			if !inQuote {
				return true
			}
		}
	}
	return false
}

// identifyViolation produces a descriptive error message for a disallowed line.
func identifyViolation(line string) string {
	fields := strings.Fields(line)
	if len(fields) == 0 {
		return "disallowed: empty statement"
	}
	// Check for bash keywords
	firstWord := fields[0]
	// Strip leading punctuation like [ or [[
	cleanWord := strings.TrimLeft(firstWord, "[")
	if cleanWord == "" {
		// Line starts with [ or [[
		if strings.HasPrefix(line, "[[") {
			return "disallowed bash logic: '[[' test expression"
		}
		return "disallowed bash logic: '[' test expression"
	}

	for _, kw := range disallowedKeywords {
		if firstWord == kw {
			return fmt.Sprintf("disallowed bash logic: '%s'", kw)
		}
	}

	// Check for command substitution
	if strings.Contains(line, "$(") || strings.Contains(line, "`") {
		return "disallowed bash logic: command substitution"
	}

	// Check for variable assignment
	if strings.Contains(firstWord, "=") && !strings.HasPrefix(firstWord, "#") {
		return fmt.Sprintf("disallowed: variable assignment '%s'", firstWord)
	}

	// Check for test brackets
	if strings.HasPrefix(line, "[") {
		return "disallowed bash logic: test expression"
	}

	return fmt.Sprintf("disallowed: '%s' (only depends, optional_depends, optional_depends_requires, optional_depends_one_of allowed)", firstWord)
}
