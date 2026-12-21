import doc_util
import doc_extract
import doc_chunker
import std.fs
import std.strbuf
import std.sysutil
import std.json

fn _print_version():
    println("cluster-doc v1.0.0 (Pure Cluster PDF/HTML/CSV/.cld -> Markdown & AI RAG Chunks)")

fn _print_help():
    println("cluster-doc v1.0.0 - Document Text Extractor for AI Agents & LLM Pipelines")
    println("")
    println("Usage:")
    println("  cluster-doc [options] <file_or_dir> [file2 ...]")
    println("")
    println("Options:")
    println("  -m, --mode <auto|pdf|html|csv|cld|text>")
    println("                         Input format (default: auto by extension)")
    println("      --chunks           Split output into heading-aware RAG chunks")
    println("      --chunk-tokens <N> Target max tokens per chunk (default: 512)")
    println("      --overlap <N>      Token overlap between chunks (default: 64)")
    println("      --json             Output JSON (full document or chunks array)")
    println("      --jsonl            Output newline-delimited JSONL chunks for vector DBs")
    println("      --stats            Print extraction & token statistics only")
    println("  -o, --out <file>       Write output to file instead of stdout")
    println("  -q, --quiet            Suppress stdout")
    println("  -v, --version          Print version")
    println("  -h, --help             Show help")

fn _collect_files(target: string, &out: vector[string]):
    if dir_exists(target) == 0:
        if path_exists(target) == 1:
            out.push(target)
        return
    entries := list_dir(target)
    i := 0
    while i < entries.len():
        name := entries[i]
        if name != "." and name != ".." and name != ".git" and name != "bin":
            full := target + "/" + name
            if dir_exists(full) == 1:
                _collect_files(full, &out)
            else:
                lp := dc_to_lower(name)
                if dc_ends_with(lp, ".pdf") == 1 or dc_ends_with(lp, ".html") == 1 or dc_ends_with(lp, ".htm") == 1 or dc_ends_with(lp, ".csv") == 1 or dc_ends_with(lp, ".tsv") == 1 or dc_ends_with(lp, ".cld") == 1 or dc_ends_with(lp, ".md") == 1 or dc_ends_with(lp, ".txt") == 1:
                    out.push(full)
        i = i + 1

fn main() -> int:
    argc := sys_argc()
    opts := dc_default_opts()
    targets := vector[string]()

    i := 0
    while i < argc:
        a := sys_arg(i)
        if a == "-h" or a == "--help":
            _print_help()
            return 0
        elif a == "-v" or a == "--version":
            _print_version()
            return 0
        elif (a == "-m" or a == "--mode") and i + 1 < argc:
            i = i + 1
            opts.mode = sys_arg(i)
        elif a == "--chunks":
            opts.chunks = 1
        elif a == "--chunk-tokens" and i + 1 < argc:
            i = i + 1
            opts.chunk_tokens = to_int(sys_arg(i))
        elif a == "--overlap" and i + 1 < argc:
            i = i + 1
            opts.overlap_tokens = to_int(sys_arg(i))
        elif a == "--json":
            opts.json_out = 1
        elif a == "--jsonl":
            opts.jsonl_out = 1
            opts.chunks = 1
        elif a == "--stats":
            opts.stats_only = 1
        elif (a == "-o" or a == "--out") and i + 1 < argc:
            i = i + 1
            opts.out_path = sys_arg(i)
        elif a == "-q" or a == "--quiet":
            opts.quiet = 1
        else:
            targets.push(a)
        i = i + 1

    if targets.len() == 0:
        println("cluster-doc v1.0.0 - Interactive Mode")
        p := dc_trim(input("Document or folder path: "))
        if len(p) == 0:
            _print_help()
            return 2
        targets.push(p)

    files := vector[string]()
    ti := 0
    while ti < targets.len():
        if path_exists(targets[ti]) == 0:
            println("Error: path not found: " + targets[ti])
            return 2
        _collect_files(targets[ti], &files)
        ti = ti + 1

    if files.len() == 0:
        println("Error: no supported documents found")
        return 2

    all_chunks := vector[RagChunk]()
    all_md := strbuf_new(4096)
    total_pages := 0

    fi := 0
    while fi < files.len():
        ed := extract_document(files[fi], opts)
        total_pages = total_pages + ed.pages
        if files.len() > 1:
            strbuf_push(&all_md, "<!-- source: " + files[fi] + " -->\n")
        strbuf_push(&all_md, ed.markdown)
        if fi + 1 < files.len():
            strbuf_push(&all_md, "\n")
        if opts.chunks == 1 or opts.stats_only == 1:
            fc := chunk_markdown(files[fi], ed.markdown, opts)
            ci := 0
            while ci < fc.len():
                ch := fc[ci]
                ch.id = all_chunks.len() + 1
                all_chunks.push(ch)
                ci = ci + 1
        fi = fi + 1

    combined_md := strbuf_take(&all_md)
    out_str := combined_md

    if opts.stats_only == 1:
        toks := dc_est_tokens(combined_md)
        out_str = "Files: " + str(files.len()) + " | Pages: " + str(total_pages) + " | Chars: " + str(len(combined_md)) + " | Est. Tokens: " + str(toks) + " | Chunks (" + str(opts.chunk_tokens) + " tok): " + str(all_chunks.len()) + "\n"
    elif opts.jsonl_out == 1:
        out_str = format_chunks_jsonl(&all_chunks)
    elif opts.chunks == 1 and opts.json_out == 1:
        out_str = format_chunks_json(&all_chunks)
    elif opts.json_out == 1:
        out_str = "{\"files\":" + str(files.len()) + ",\"pages\":" + str(total_pages) + ",\"tokens_est\":" + str(dc_est_tokens(combined_md)) + ",\"markdown\":" + json_quote(combined_md) + "}\n"

    if len(opts.out_path) > 0:
        write_text(opts.out_path, out_str)
    elif opts.quiet == 0:
        print(out_str)

    return 0
