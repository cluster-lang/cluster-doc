# `cluster-doc` Benchmark & Feature Comparison

Measured on Linux (`x86_64`) comparing `cluster-doc v1.0.0` (`bin/cluster-doc`, **115 KB** native LLVM `-O2` binary, zero dependencies) against Python 3 and AI document pipelines (`pymupdf`, `unstructured`, `langchain`).

---

## 1. Cold-Start / Wake-Up Overhead + Combined Total Time

| Workload | Tool | Wake-Up (min / avg) | Task Time (avg) | **Combined Total (Wake-Up + Task)** | Binary / Runtime Size |
| :--- | :--- | :---: | :---: | :---: | :---: |
| **Cold Start (`--version` / `pass`)** | **`cluster-doc` (Cluster)** | **0.30 ms / 0.34 ms** | — | **0.34 ms** | **115 KB (0 deps)** |
| Cold Start | `python3` | 7.24 ms / 7.95 ms | — | 7.95 ms | ~50+ MB runtime |
| **500-Paragraph HTML -> Markdown -> JSONL RAG Chunks** | **`cluster-doc --jsonl`** | 0.34 ms | 1.17 ms | **1.51 ms** | **115 KB (0 deps)** |
| 500-Paragraph HTML -> Text -> JSONL Chunks | `python3` (`re` + `json`) | 7.95 ms | 9.29 ms | 17.24 ms | Python 3 *(500+ MB with `unstructured`)* |

> **Summary:** `cluster-doc` wakes up **~23.4× faster** than Python 3 (`0.34 ms` vs `7.95 ms`) and extracts + chunks 500 HTML paragraphs into RAG JSONL **~11.4× faster** (`1.51 ms` vs `17.24 ms`), replacing 500+ MB Python AI document stacks with a **115 KB** native binary.

---

## 2. Direct Feature Comparison

| Feature | `cluster-doc` | `pymupdf` + `langchain` | `unstructured` (Python) | `pandoc` (Haskell) |
| :--- | :---: | :---: | :---: | :---: |
| **PDF (`/FlateDecode`) -> Markdown** | ✅ | ✅ | ✅ | ❌ (writer only) |
| **HTML -> Clean Markdown (Script Strip, Links, Tables)** | ✅ | ⚠️ (needs BeautifulSoup) | ✅ | ✅ |
| **CSV / TSV -> GFM Markdown Tables** | ✅ | ⚠️ | ✅ | ⚠️ |
| **`.cld` (Cluster Document) -> Markdown** | ✅ | ❌ | ❌ | ❌ |
| **Heading-Aware RAG Chunker (`--chunk-tokens`, `--overlap`)** | ✅ | ✅ | ✅ | ❌ |
| **Vector-DB Ready `--jsonl` & `--json` Output** | ✅ | ⚠️ | ✅ | ❌ |
| **Folder Batch Extraction** | ✅ | ⚠️ | ⚠️ | ❌ |
| **Single Zero-Dependency Tiny Binary** | ✅ (**115 KB**) | ❌ (~500+ MB) | ❌ (~1+ GB) | ❌ (~100+ MB) |
