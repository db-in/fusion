#!/bin/sh
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SERVE=0
PORT="${FUSION_SITE_PORT:-8080}"
while [ $# -gt 0 ]; do
	case "$1" in
		--serve) SERVE=1; shift ;;
		--port) PORT="$2"; shift 2 ;;
		*) echo "Unknown option: $1" >&2; echo "Usage: Scripts/build-site.sh [--serve] [--port N]" >&2; exit 64 ;;
	esac
done

BUILD="${ROOT}/.build"
SCRATCH="${BUILD}/docs-ios"
SYMBOLS="${BUILD}/symbolgraphs"
SITE="${BUILD}/site"
PAGES="${SITE}/fusion"
CATALOG="${ROOT}/Fusion/Core/Sources/Fusion.docc"
REPORT="${ROOT}/Benchmarks/report.html"
TRIPLE="arm64-apple-ios17.0-simulator"

echo "=== Fusion site ==="

SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"

echo "--- Build Fusion for the iOS simulator"
swift build --disable-sandbox --target Fusion --triple "$TRIPLE" --sdk "$SDK" --scratch-path "$SCRATCH"

echo "--- Extract symbol graphs"
MODULE_DIR="$(dirname "$(find "$SCRATCH" -name Fusion.swiftmodule -not -path '*Intermediates*' | head -n 1)")"
mkdir -p "$SYMBOLS"
xcrun swift-symbolgraph-extract -module-name Fusion -target "$TRIPLE" -sdk "$SDK" -I "$MODULE_DIR" -minimum-access-level public -skip-synthesized-members -output-dir "$SYMBOLS"

echo "--- Convert DocC catalog for static hosting"
rm -rf "${PAGES}/docs"
mkdir -p "${PAGES}/docs"
xcrun docc convert "$CATALOG" \
	--fallback-display-name Fusion \
	--fallback-bundle-identifier com.dbin.Fusion \
	--additional-symbol-graph-dir "$SYMBOLS" \
	--transform-for-static-hosting \
	--hosting-base-path fusion/docs \
	--experimental-enable-custom-templates \
	--warnings-as-errors \
	--output-path "${PAGES}/docs"

echo "--- Apply the Fusion theme to every documentation page"
DOCS_HEAD='<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,500;12..96,700\&family=JetBrains+Mono:wght@400;600\&family=Public+Sans:wght@400;500;600\&display=swap"><link rel="stylesheet" href="/fusion/docs.css"><script src="/fusion/docs.js"></script></head>'
find "${PAGES}/docs" -name "*.html" -exec sed -i '' "s#</head>#${DOCS_HEAD}#" {} \;

echo "--- Copy landing page"
cp -R "${ROOT}/Site/." "${PAGES}/"

echo "--- Publish benchmark dashboard for static hosting"
mkdir -p "${PAGES}/benchmarks"
awk '
	/<meta name="color-scheme"/ && !meta {
		print
		print "<meta name=\"fusion-hosted\" content=\"github-pages\">"
		print "<link rel=\"stylesheet\" href=\"/fusion/nav.css\">"
		print "<script src=\"/fusion/nav.js\" defer></script>"
		meta = 1
		next
	}
	{ print }
' "$REPORT" > "${PAGES}/benchmarks/index.html"

touch "${PAGES}/.nojekyll"

echo "=== Done ==="
echo "Site: ${PAGES}"

if [ "$SERVE" = "1" ]; then
	echo "Serving http://localhost:${PORT}/fusion/"
	exec python3 -m http.server "$PORT" --directory "$SITE"
fi
