# `cluster-doc` — Document Text Extractor: PDF / HTML / CSV / `.cld` → Markdown & AI Chunks

> **Status:** This project is under active development — new features will be continuously added over time, and it is **ready for testing and real-world use**.

`cluster-doc` is a **115 KB** zero-dependency native CLI tool written in pure **Cluster** (`cl`) that replaces 500+ MB Python (`pymupdf` / `unstructured` / `langchain`) installs in AI & RAG pipelines:

- **Multi-Format Extraction**:
  - **PDF (`.pdf`)**: Pure-Cluster `/FlateDecode` stream & `BT...ET` text extractor -> per-page Markdown.
  - **HTML (`.html`, `.htm`)**: Strips `<script>`/`<style>`/`<svg>`, converts headings, links, lists, blockquotes, code blocks, and HTML tables into clean Markdown.
  - **CSV / TSV (`.csv`, `.tsv`)**: Converts tabular data into GitHub-Flavored Markdown tables.
  - **Cluster Docs (`.cld`)** & Plain Text / Markdown.
- **Heading-Aware AI RAG Chunker**: Splits documents at heading/paragraph boundaries with configurable `--chunk-tokens` (default `512`) and `--overlap` (default `64`), outputting `--jsonl` or `--json` with `id`, `source`, `heading`, `tokens_est`, and `text`.
- **Directory Batch Mode & Token Stats**: Pass a folder to extract & chunk an entire documentation tree at once (`--stats`).

---

## Quick Usage

```bash
# Convert a PDF or HTML page to clean Markdown
cluster-doc spec.pdf -o spec.md

# Extract a folder of PDFs/HTML/CSVs into JSONL RAG chunks for vector DBs
cluster-doc --jsonl --chunk-tokens 512 --overlap 64 ./docs -o chunks.jsonl

# Check estimated token & chunk counts
cluster-doc --stats ./docs
```

---

## Building & Testing

```bash
# Build native Linux binary
cl build --llvm -O2 src/main.cl -o bin/cluster-doc

# Run full test suite (20 assertions)
bash tests/run_all.sh
```

Cross-platform artifacts:
- Linux (`x86_64`): `bin/cluster-doc` (`115 KB`)
- Windows (`x86_64`): `bin/cluster-doc.exe` (`154 KB`)
- macOS (`arm64`): `dist/darwin-arm64/cluster-doc.o` (`124 KB`)

---

## License

Non-Commercial License — Copyright (c) 2026 `zk-mohammad` (`zk-mohammad@proton.me`). See [LICENSE](LICENSE).
