import std.strbuf
import std.fs
import std.binpack
import std.compress
import std.csv
import doc_util

// --- PDF Extractor ---
fn _dx_find_bytes(&b: vector[int], pat: string, start: int) -> int:
    n := b.len()
    np := len(pat)
    if np == 0 or start + np > n: return -1
    i := start
    while i <= n - np:
        ok := 1
        j := 0
        while j < np:
            if b[i + j] != (byte_at(pat, j) & 255):
                ok = 0
                break
            j = j + 1
        if ok == 1: return i
        i = i + 1
    return -1

fn _dx_bytes_to_str(&b: vector[int], a: int, z: int) -> string:
    sb := strbuf_new(z - a + 4)
    i := a
    while i < z:
        strbuf_push_char(&sb, b[i])
        i = i + 1
    return strbuf_take(&sb)

fn _dx_pdf_stream_text(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n / 2 + 16)
    i := 0
    while i < n:
        c := byte_at(s, i) & 255
        if c == 40:
            i = i + 1
            depth := 1
            txt := strbuf_new(64)
            while i < n and depth > 0:
                ch := byte_at(s, i) & 255
                if ch == 92 and i + 1 < n:
                    nx := byte_at(s, i + 1) & 255
                    if nx == 110: strbuf_push_char(&txt, 10)
                    elif nx == 114: strbuf_push_char(&txt, 13)
                    elif nx == 116: strbuf_push_char(&txt, 9)
                    else: strbuf_push_char(&txt, nx)
                    i = i + 2
                elif ch == 40:
                    depth = depth + 1
                    strbuf_push_char(&txt, ch)
                    i = i + 1
                elif ch == 41:
                    depth = depth - 1
                    if depth > 0: strbuf_push_char(&txt, ch)
                    i = i + 1
                else:
                    strbuf_push_char(&txt, ch)
                    i = i + 1
            part := strbuf_take(&txt)
            if len(part) > 0: strbuf_push(&sb, part)
        elif c == 84 and i + 1 < n:
            c2 := byte_at(s, i + 1) & 255
            if c2 == 100 or c2 == 68 or c2 == 42 or c2 == 109: strbuf_push_char(&sb, 10)
            elif c2 == 106: strbuf_push_char(&sb, 32)
            i = i + 1
        elif c == 69 and i + 1 < n and (byte_at(s, i + 1) & 255) == 84:
            strbuf_push_char(&sb, 10)
            i = i + 2
        else:
            i = i + 1
    return dc_trim(strbuf_take(&sb))

fn extract_pdf(path: string) -> ExtractedDoc:
    bb := binbuf_from_file(path)
    if bb.buf == null or bb.len <= 0:
        binbuf_free(bb)
        return ExtractedDoc("pdf", path, 0, "")
    b := vector[int]()
    bi := 0
    while bi < bb.len:
        b.push(bin_read_u8(bb.buf, bi))
        bi = bi + 1
    binbuf_free(bb)

    md := strbuf_new(2048)
    pages := 0
    pos := 0
    while pos < b.len():
        s_idx := _dx_find_bytes(&b, "stream", pos)
        if s_idx < 0:
            break
        look_a := s_idx - 256
        if look_a < 0: look_a = 0
        dict_s := _dx_bytes_to_str(&b, look_a, s_idx)
        is_flate := dc_contains(dict_s, "/FlateDecode")

        d_start := s_idx + 6
        if d_start < b.len() and b[d_start] == 13: d_start = d_start + 1
        if d_start < b.len() and b[d_start] == 10: d_start = d_start + 1
        e_idx := _dx_find_bytes(&b, "endstream", d_start)
        if e_idx < 0:
            break
        d_end := e_idx
        if d_end > d_start and b[d_end - 1] == 10: d_end = d_end - 1
        if d_end > d_start and b[d_end - 1] == 13: d_end = d_end - 1

        st_str := ""
        if is_flate == 1:
            if d_start + 2 < d_end:
                zbuf := vector[int]()
                k := d_start + 2
                while k < d_end:
                    zbuf.push(b[k])
                    k = k + 1
                raw := deflate_decompress(&zbuf)
                st_str = cmp_bytes_to_str(&raw)
        else:
            st_str = _dx_bytes_to_str(&b, d_start, d_end)

        if dc_contains(st_str, "BT") == 1 or dc_contains(st_str, "Tj") == 1 or dc_contains(st_str, "TJ") == 1:
            txt := _dx_pdf_stream_text(st_str)
            if len(txt) > 0:
                pages = pages + 1
                if pages > 1: strbuf_push(&md, "\n\n")
                strbuf_push(&md, "## Page " + str(pages) + "\n\n")
                strbuf_push(&md, txt)
                strbuf_push_char(&md, 10)
        pos = e_idx + 9

    return ExtractedDoc("pdf", path, pages, dc_trim(strbuf_take(&md)) + "\n")

// --- HTML Extractor ---
fn _dx_decode_entities(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 8)
    i := 0
    while i < n:
        c := byte_at(s, i) & 255
        if c == 38:
            if i + 4 <= n and substring(s, i, 4) == "&lt;":
                strbuf_push_char(&sb, 60); i = i + 4
            elif i + 4 <= n and substring(s, i, 4) == "&gt;":
                strbuf_push_char(&sb, 62); i = i + 4
            elif i + 5 <= n and substring(s, i, 5) == "&amp;":
                strbuf_push_char(&sb, 38); i = i + 5
            elif i + 6 <= n and substring(s, i, 6) == "&quot;":
                strbuf_push_char(&sb, 34); i = i + 6
            elif i + 5 <= n and substring(s, i, 5) == "&#39;":
                strbuf_push_char(&sb, 39); i = i + 5
            elif i + 6 <= n and substring(s, i, 6) == "&nbsp;":
                strbuf_push_char(&sb, 32); i = i + 6
            else:
                strbuf_push_char(&sb, c); i = i + 1
        else:
            strbuf_push_char(&sb, c); i = i + 1
    return strbuf_take(&sb)

fn _dx_extract_href(tag: string) -> string:
    lt := dc_to_lower(tag)
    n := len(lt)
    i := 0
    while i + 5 < n:
        if substring(lt, i, 5) == "href=":
            p := i + 5
            if p < n and ((byte_at(tag, p) & 255) == 34 or (byte_at(tag, p) & 255) == 39):
                q := byte_at(tag, p) & 255
                p = p + 1
                sb := strbuf_new(64)
                while p < n and (byte_at(tag, p) & 255) != q:
                    strbuf_push_char(&sb, byte_at(tag, p) & 255)
                    p = p + 1
                return strbuf_take(&sb)
        i = i + 1
    return ""

fn extract_html(path: string) -> ExtractedDoc:
    src := read_text(path)
    n := len(src)
    sb := strbuf_new(n / 2 + 128)
    title := path
    in_skip := 0
    in_pre := 0
    in_a := 0
    a_href := ""
    a_text := strbuf_new(64)
    row_cells := vector[string]()
    in_cell := 0
    cell_sb := strbuf_new(64)
    is_hdr_row := 0
    i := 0

    while i < n:
        c := byte_at(src, i) & 255
        if c == 60:
            // Tag
            gt := i + 1
            while gt < n and (byte_at(src, gt) & 255) != 62:
                gt = gt + 1
            raw_tag := substring(src, i + 1, gt - i - 1)
            ltag := dc_to_lower(dc_trim(raw_tag))
            if gt < n: i = gt + 1
            else: i = n

            if dc_starts_with(ltag, "script") == 1 or dc_starts_with(ltag, "style") == 1 or dc_starts_with(ltag, "svg") == 1:
                in_skip = 1
            elif dc_starts_with(ltag, "/script") == 1 or dc_starts_with(ltag, "/style") == 1 or dc_starts_with(ltag, "/svg") == 1:
                in_skip = 0
            elif in_skip == 0:
                if dc_starts_with(ltag, "h1") == 1: strbuf_push(&sb, "\n# ")
                elif dc_starts_with(ltag, "h2") == 1: strbuf_push(&sb, "\n## ")
                elif dc_starts_with(ltag, "h3") == 1: strbuf_push(&sb, "\n### ")
                elif dc_starts_with(ltag, "h4") == 1: strbuf_push(&sb, "\n#### ")
                elif dc_starts_with(ltag, "/h1") == 1 or dc_starts_with(ltag, "/h2") == 1 or dc_starts_with(ltag, "/h3") == 1 or dc_starts_with(ltag, "/h4") == 1:
                    strbuf_push(&sb, "\n\n")
                elif ltag == "p" or ltag == "/p" or ltag == "br" or ltag == "br/":
                    strbuf_push(&sb, "\n\n")
                elif dc_starts_with(ltag, "li") == 1:
                    strbuf_push(&sb, "\n- ")
                elif dc_starts_with(ltag, "blockquote") == 1:
                    strbuf_push(&sb, "\n> ")
                elif dc_starts_with(ltag, "pre") == 1:
                    in_pre = 1
                    strbuf_push(&sb, "\n```\n")
                elif ltag == "/pre":
                    in_pre = 0
                    strbuf_push(&sb, "\n```\n")
                elif dc_starts_with(ltag, "a ") == 1:
                    in_a = 1
                    a_href = _dx_extract_href(raw_tag)
                    strbuf_clear(&a_text)
                elif ltag == "/a":
                    in_a = 0
                    at := dc_trim(strbuf_finish(&a_text))
                    if len(a_href) > 0:
                        strbuf_push(&sb, "[" + at + "](" + a_href + ")")
                    else:
                        strbuf_push(&sb, at)
                elif dc_starts_with(ltag, "tr") == 1:
                    row_cells = vector[string]()
                    is_hdr_row = 0
                elif ltag == "/tr":
                    if row_cells.len() > 0:
                        strbuf_push(&sb, "\n| ")
                        ci := 0
                        while ci < row_cells.len():
                            strbuf_push(&sb, row_cells[ci] + " | ")
                            ci = ci + 1
                        if is_hdr_row == 1:
                            strbuf_push(&sb, "\n| ")
                            ci = 0
                            while ci < row_cells.len():
                                strbuf_push(&sb, ":--- | ")
                                ci = ci + 1
                elif dc_starts_with(ltag, "th") == 1 or dc_starts_with(ltag, "td") == 1:
                    if dc_starts_with(ltag, "th") == 1: is_hdr_row = 1
                    in_cell = 1
                    strbuf_clear(&cell_sb)
                elif ltag == "/th" or ltag == "/td":
                    in_cell = 0
                    row_cells.push(dc_trim(_dx_decode_entities(strbuf_finish(&cell_sb))))
        else:
            if in_skip == 0:
                if c == 10 or c == 13 or c == 9:
                    if in_pre == 1:
                        strbuf_push_char(&sb, c)
                    elif in_cell == 1:
                        strbuf_push_char(&cell_sb, 32)
                    elif in_a == 1:
                        strbuf_push_char(&a_text, 32)
                    else:
                        strbuf_push_char(&sb, 32)
                else:
                    if in_cell == 1: strbuf_push_char(&cell_sb, c)
                    elif in_a == 1: strbuf_push_char(&a_text, c)
                    else: strbuf_push_char(&sb, c)
            i = i + 1

    strbuf_free(&a_text)
    strbuf_free(&cell_sb)
    raw_md := _dx_decode_entities(strbuf_take(&sb))
    // Collapse excess spaces/newlines per line
    lines := dc_split_lines(raw_md)
    out_sb := strbuf_new(len(raw_md) + 16)
    li := 0
    blank_cnt := 0
    while li < lines.len():
        tln := dc_trim(lines[li])
        if len(tln) == 0:
            blank_cnt = blank_cnt + 1
            if blank_cnt <= 1:
                strbuf_push_char(&out_sb, 10)
        else:
            blank_cnt = 0
            strbuf_push(&out_sb, tln)
            strbuf_push_char(&out_sb, 10)
        li = li + 1
    return ExtractedDoc("html", title, 1, dc_trim(strbuf_take(&out_sb)) + "\n")

// --- CSV Extractor -> GFM Table ---
fn extract_csv(path: string) -> ExtractedDoc:
    delim := 44
    if dc_ends_with(dc_to_lower(path), ".tsv") == 1:
        delim = 9
    rows := csv_parse(read_text(path), delim)
    sb := strbuf_new(1024)
    if rows.len() > 0:
        hdr := rows[0]
        strbuf_push(&sb, "| ")
        c := 0
        while c < hdr.len():
            strbuf_push(&sb, hdr[c] + " | ")
            c = c + 1
        strbuf_push(&sb, "\n| ")
        c = 0
        while c < hdr.len():
            strbuf_push(&sb, ":--- | ")
            c = c + 1
        strbuf_push_char(&sb, 10)
        r := 1
        while r < rows.len():
            row := rows[r]
            strbuf_push(&sb, "| ")
            c = 0
            while c < hdr.len():
                val := ""
                if c < row.len(): val = row[c]
                strbuf_push(&sb, val + " | ")
                c = c + 1
            strbuf_push_char(&sb, 10)
            r = r + 1
    return ExtractedDoc("csv", path, 1, strbuf_take(&sb))

// --- .cld Extractor ---
fn extract_cld(path: string) -> ExtractedDoc:
    lines := dc_split_lines(read_text(path))
    sb := strbuf_new(1024)
    title := path
    i := 0
    while i < lines.len():
        ln := dc_trim(lines[i])
        if dc_starts_with(ln, "title:") == 1:
            t := dc_trim(substring(ln, 6, len(ln) - 6))
            if len(t) > 0:
                title = t
                strbuf_push(&sb, "# " + t + "\n\n")
        elif dc_starts_with(ln, "@h1 ") == 1:
            strbuf_push(&sb, "# " + dc_trim(substring(ln, 4, len(ln) - 4)) + "\n\n")
        elif dc_starts_with(ln, "@h2 ") == 1:
            strbuf_push(&sb, "## " + dc_trim(substring(ln, 4, len(ln) - 4)) + "\n\n")
        elif dc_starts_with(ln, "---") == 1 or dc_starts_with(ln, "layout:") == 1:
            i = i + 1
            continue
        else:
            strbuf_push(&sb, lines[i] + "\n")
        i = i + 1
    return ExtractedDoc("cld", title, 1, dc_trim(strbuf_take(&sb)) + "\n")

fn extract_document(path: string, opts: DocOpts) -> ExtractedDoc:
    mode := dc_detect_mode(path, opts.mode)
    if mode == "pdf": return extract_pdf(path)
    if mode == "html": return extract_html(path)
    if mode == "csv": return extract_csv(path)
    if mode == "cld": return extract_cld(path)
    return ExtractedDoc("text", path, 1, dc_trim(read_text(path)) + "\n")
