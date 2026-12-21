import std.strbuf
import std.json
import doc_util

fn chunk_markdown(source: string, md: string, opts: DocOpts) -> vector[RagChunk]:
    chunks := vector[RagChunk]()
    lines := dc_split_lines(md)
    max_chars := opts.chunk_tokens * 4
    if max_chars < 64: max_chars = 64
    overlap_chars := opts.overlap_tokens * 4
    if overlap_chars >= max_chars: overlap_chars = max_chars / 4

    cur_heading := ""
    cur_sb := strbuf_new(max_chars + 128)
    cid := 1

    i := 0
    while i < lines.len():
        ln := lines[i]
        is_hdr := 0
        if dc_starts_with(ln, "#") == 1 and dc_contains(ln, " ") == 1:
            is_hdr = 1

        // Flush on major heading boundary if current chunk has substantial content
        if is_hdr == 1 and cur_sb.len >= max_chars / 3:
            txt := dc_trim(strbuf_finish(&cur_sb))
            if len(txt) > 0:
                chunks.push(RagChunk(cid, source, cur_heading, dc_est_tokens(txt), txt))
                cid = cid + 1
            strbuf_clear(&cur_sb)

        if is_hdr == 1:
            cur_heading = dc_trim(ln)

        if cur_sb.len > 0 and cur_sb.len + len(ln) + 1 > max_chars:
            txt2 := dc_trim(strbuf_finish(&cur_sb))
            if len(txt2) > 0:
                chunks.push(RagChunk(cid, source, cur_heading, dc_est_tokens(txt2), txt2))
                cid = cid + 1
            // Carry overlap tail
            strbuf_clear(&cur_sb)
            if overlap_chars > 0 and len(txt2) > overlap_chars:
                tail_s := substring(txt2, len(txt2) - overlap_chars, overlap_chars)
                strbuf_push(&cur_sb, tail_s)
                strbuf_push_char(&cur_sb, 10)

        strbuf_push(&cur_sb, ln)
        strbuf_push_char(&cur_sb, 10)
        i = i + 1

    if cur_sb.len > 0:
        txt3 := dc_trim(strbuf_finish(&cur_sb))
        if len(txt3) > 0:
            chunks.push(RagChunk(cid, source, cur_heading, dc_est_tokens(txt3), txt3))
    strbuf_free(&cur_sb)
    return chunks

fn format_chunks_json(&chunks: vector[RagChunk]) -> string:
    sb := strbuf_new(2048)
    strbuf_push(&sb, "{\"chunks\":[")
    i := 0
    while i < chunks.len():
        if i > 0: strbuf_push(&sb, ",")
        c := chunks[i]
        strbuf_push(&sb, "{\"id\":")
        strbuf_push_int(&sb, c.id)
        strbuf_push(&sb, ",\"source\":")
        strbuf_push(&sb, json_quote(c.source))
        strbuf_push(&sb, ",\"heading\":")
        strbuf_push(&sb, json_quote(c.heading))
        strbuf_push(&sb, ",\"tokens_est\":")
        strbuf_push_int(&sb, c.tokens_est)
        strbuf_push(&sb, ",\"text\":")
        strbuf_push(&sb, json_quote(c.text))
        strbuf_push(&sb, "}")
        i = i + 1
    strbuf_push(&sb, "],\"count\":")
    strbuf_push_int(&sb, chunks.len())
    strbuf_push(&sb, "}")
    return strbuf_take(&sb)

fn format_chunks_jsonl(&chunks: vector[RagChunk]) -> string:
    sb := strbuf_new(2048)
    i := 0
    while i < chunks.len():
        c := chunks[i]
        strbuf_push(&sb, "{\"id\":")
        strbuf_push_int(&sb, c.id)
        strbuf_push(&sb, ",\"source\":")
        strbuf_push(&sb, json_quote(c.source))
        strbuf_push(&sb, ",\"heading\":")
        strbuf_push(&sb, json_quote(c.heading))
        strbuf_push(&sb, ",\"tokens_est\":")
        strbuf_push_int(&sb, c.tokens_est)
        strbuf_push(&sb, ",\"text\":")
        strbuf_push(&sb, json_quote(c.text))
        strbuf_push(&sb, "}\n")
        i = i + 1
    return strbuf_take(&sb)
