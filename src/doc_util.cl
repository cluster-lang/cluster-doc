import std.strbuf

model DocOpts:
    mode: string
    chunks: int
    chunk_tokens: int
    overlap_tokens: int
    json_out: int
    jsonl_out: int
    stats_only: int
    out_path: string
    quiet: int

model ExtractedDoc:
    kind: string
    title: string
    pages: int
    markdown: string

model RagChunk:
    id: int
    source: string
    heading: string
    tokens_est: int
    text: string

fn dc_default_opts() -> DocOpts:
    return DocOpts("auto", 0, 512, 64, 0, 0, 0, "", 0)

fn dc_to_lower(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 2)
    i := 0
    while i < n:
        c := byte_at(s, i) & 255
        if c >= 65 and c <= 90: strbuf_push_char(&sb, c + 32)
        else: strbuf_push_char(&sb, c)
        i = i + 1
    return strbuf_take(&sb)

fn dc_ends_with(s: string, suf: string) -> int:
    ns := len(s)
    nf := len(suf)
    if nf > ns: return 0
    i := 0
    while i < nf:
        if byte_at(s, ns - nf + i) != byte_at(suf, i): return 0
        i = i + 1
    return 1

fn dc_starts_with(s: string, pre: string) -> int:
    ns := len(s)
    np := len(pre)
    if np > ns: return 0
    i := 0
    while i < np:
        if byte_at(s, i) != byte_at(pre, i): return 0
        i = i + 1
    return 1

fn dc_trim(s: string) -> string:
    n := len(s)
    a := 0
    while a < n:
        c := byte_at(s, a) & 255
        if c != 32 and c != 9 and c != 13 and c != 10: break
        a = a + 1
    b := n
    while b > a:
        c2 := byte_at(s, b - 1) & 255
        if c2 != 32 and c2 != 9 and c2 != 13 and c2 != 10: break
        b = b - 1
    if a == 0 and b == n: return s
    sb := strbuf_new(b - a + 2)
    i := a
    while i < b:
        strbuf_push_char(&sb, byte_at(s, i) & 255)
        i = i + 1
    return strbuf_take(&sb)

fn dc_contains(hay: string, needle: string) -> int:
    nh := len(hay)
    nn := len(needle)
    if nn == 0: return 1
    if nn > nh: return 0
    i := 0
    while i <= nh - nn:
        ok := 1
        j := 0
        while j < nn:
            if byte_at(hay, i + j) != byte_at(needle, j):
                ok = 0
                break
            j = j + 1
        if ok == 1: return 1
        i = i + 1
    return 0

fn dc_detect_mode(path: string, explicit_mode: string) -> string:
    if explicit_mode != "auto" and len(explicit_mode) > 0:
        return explicit_mode
    lp := dc_to_lower(path)
    if dc_ends_with(lp, ".pdf") == 1: return "pdf"
    if dc_ends_with(lp, ".html") == 1 or dc_ends_with(lp, ".htm") == 1: return "html"
    if dc_ends_with(lp, ".csv") == 1 or dc_ends_with(lp, ".tsv") == 1: return "csv"
    if dc_ends_with(lp, ".cld") == 1: return "cld"
    return "text"

fn dc_est_tokens(s: string) -> int:
    n := len(s)
    if n == 0: return 0
    t := (n + 3) / 4
    if t < 1: t = 1
    return t

fn dc_split_lines(s: string) -> vector[string]:
    lines := vector[string]()
    n := len(s)
    if n == 0: return lines
    sb := strbuf_new(128)
    i := 0
    while i < n:
        c := byte_at(s, i) & 255
        if c == 10:
            lines.push(strbuf_finish(&sb))
            strbuf_clear(&sb)
        elif c == 13:
            if i + 1 < n and (byte_at(s, i + 1) & 255) == 10:
                i = i + 1
            lines.push(strbuf_finish(&sb))
            strbuf_clear(&sb)
        else:
            strbuf_push_char(&sb, c)
        i = i + 1
    if sb.len > 0:
        lines.push(strbuf_finish(&sb))
    strbuf_free(&sb)
    return lines
