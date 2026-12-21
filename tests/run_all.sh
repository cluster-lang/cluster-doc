#!/usr/bin/env bash
set -u

BIN="./bin/cluster-doc"
TMP="tests/tmp_out"
rm -rf "$TMP"
mkdir -p "$TMP/docs"

pass=0
fail=0

assert_eq() {
    local desc="$1" got="$2" exp="$3"
    if [ "$got" = "$exp" ]; then
        echo "  [PASS] $desc"
        pass=$((pass + 1))
    else
        echo "  [FAIL] $desc: expected '$exp', got '$got'"
        fail=$((fail + 1))
    fi
}

assert_contains() {
    local desc="$1" hay="$2" needle="$3"
    if echo "$hay" | grep -qF -- "$needle"; then
        echo "  [PASS] $desc"
        pass=$((pass + 1))
    else
        echo "  [FAIL] $desc: missing '$needle'"
        fail=$((fail + 1))
    fi
}

echo "=== 1. CLI Version & Help ==="
v_out=$($BIN --version)
assert_contains "version output" "$v_out" "cluster-doc v1.0.0"
$BIN --help >/dev/null
assert_eq "help exit 0" "$?" "0"

echo "=== 2. HTML -> Clean Markdown (Script Strip, Links, Tables) ==="
cat > "$TMP/docs/page.html" <<'EOF'
<html><head><style>body{color:red}</style><script>alert(1)</script></head>
<body>
<h1>Cluster Guide</h1>
<p>Welcome to <a href="https://cluster.dev">Cluster</a> &amp; AI workflows.</p>
<ul><li>Zero dependencies</li><li>Fast native binary</li></ul>
<table><tr><th>Tool</th><th>Size</th></tr><tr><td>cluster-doc</td><td>115 KB</td></tr></table>
</body></html>
EOF

h_md=$($BIN "$TMP/docs/page.html")
assert_eq "html exit 0" "$?" "0"
assert_contains "h1 heading" "$h_md" "# Cluster Guide"
assert_contains "link markdown" "$h_md" "[Cluster](https://cluster.dev)"
assert_contains "list item" "$h_md" "- Zero dependencies"
assert_contains "table header" "$h_md" "| Tool | Size |"
if echo "$h_md" | grep -qF "alert(1)"; then
    echo "  [FAIL] script tag leaked"
    fail=$((fail + 1))
else
    echo "  [PASS] script/style stripped"
    pass=$((pass + 1))
fi

echo "=== 3. CSV -> GFM Table ==="
printf "id,model,tokens\n1,cluster-doc,512\n2,pymupdf,512\n" > "$TMP/docs/data.csv"
c_md=$($BIN "$TMP/docs/data.csv")
assert_contains "csv gfm row" "$c_md" "| 1 | cluster-doc | 512 |"

echo "=== 4. .cld -> Markdown ==="
printf "title: Architecture Overview\n@h2 Core Engine\nPure Cluster parser.\n" > "$TMP/docs/arch.cld"
cld_md=$($BIN "$TMP/docs/arch.cld")
assert_contains "cld title" "$cld_md" "# Architecture Overview"
assert_contains "cld h2" "$cld_md" "## Core Engine"

echo "=== 5. PDF (FlateDecode) -> Markdown ==="
python3 - <<'PY'
import zlib
def write_pdf(path, pages):
    objs, kids, idx = [], [], 3
    for txt in pages:
        page_id, cont_id = idx, idx + 1
        kids.append(f"{page_id} 0 R")
        raw = f"BT /F1 12 Tf 72 720 Td ({txt}) Tj ET".encode()
        comp = zlib.compress(raw)
        objs.append((page_id, f"<< /Type /Page /Parent 2 0 R /Contents {cont_id} 0 R >>".encode()))
        objs.append((cont_id, f"<< /Length {len(comp)} /Filter /FlateDecode >>\nstream\n".encode() + comp + b"\nendstream"))
        idx += 2
    out = bytearray(b"%PDF-1.4\n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n")
    out.extend(f"2 0 obj << /Type /Pages /Kids [{' '.join(kids)}] /Count {len(kids)} >> endobj\n".encode())
    for oid, body in objs:
        out.extend(f"{oid} 0 obj\n".encode() + body + b"\nendobj\n")
    out.extend(b"%%EOF\n")
    with open(path, "wb") as f: f.write(out)

write_pdf("tests/tmp_out/docs/spec.pdf", ["Cluster RAG Spec Page 1", "Vector Chunks Page 2"])
PY
p_md=$($BIN "$TMP/docs/spec.pdf")
assert_eq "pdf exit 0" "$?" "0"
assert_contains "pdf page 1" "$p_md" "## Page 1"
assert_contains "pdf text 1" "$p_md" "Cluster RAG Spec Page 1"
assert_contains "pdf text 2" "$p_md" "Vector Chunks Page 2"

echo "=== 6. RAG Chunker (--jsonl & --json & --stats) & Folder Batch ==="
jl_out=$($BIN --jsonl --chunk-tokens 25 --overlap 5 "$TMP/docs")
assert_eq "folder jsonl exit 0" "$?" "0"
assert_contains "jsonl chunk id 1" "$jl_out" "\"id\":1"
assert_contains "jsonl tokens_est" "$jl_out" "\"tokens_est\":"

st_out=$($BIN --stats --chunk-tokens 40 "$TMP/docs")
assert_contains "stats files 4" "$st_out" "Files: 4"
assert_contains "stats pages" "$st_out" "Pages: 5"

echo "========================================"
echo "PASSED: $pass  FAILED: $fail"
if [ "$fail" -ne 0 ]; then
    exit 1
fi
echo "ALL CLUSTER-DOC TESTS PASSED!"
