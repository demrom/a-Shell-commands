#!/bin/sh
# Run through a-Shell's public Dash entry point in a disposable app container.
# Usage: dash accept.sh http://CATALOG_HOST:PORT [numbat sd coreutils yq fq betterleaks]
if [ "$#" -lt 1 ]; then
	echo 'Usage: dash accept.sh CATALOG_URL [numbat sd coreutils yq fq betterleaks]' >&2
	exit 2
fi
export PKG_SERVER="$1"
shift
if [ "$#" -eq 0 ]; then
	set -- numbat sd coreutils yq fq betterleaks
fi

engine=${WASM_PKG_ENGINE:-wasmkit}
case "$engine" in
	wasmkit|wasm) ;;
	*) echo "Unknown engine: $engine" >&2; exit 2;;
esac
project="$HOME/Documents/wasm-pkg-accept-$engine"
mkdir -p "$project" || exit 1
cd "$project" || exit 1
printf 'alpha beta\n' > input.txt
printf '%s' abc > abc.txt
printf 'items: [2, 3]\n' > input.yaml
printf '%s\n' WASI_TEST_MARKER_12345 > scan.txt
printf '%s\n' '[[rules]]' 'id = "wasm-pkg-fixture"' 'description = "Synthetic acceptance marker"' \
	"regex = 'WASI_TEST_MARKER_[0-9]{5}'" > scan.toml
# A 1x1 grayscale PNG; write bytes with Dash, without another pkg dependency.
printf '%b' '\0211\0120\0116\0107\0015\0012\0032\0012\0000\0000\0000\0015\0111\0110\0104\0122\0000\0000\0000\0001\0000\0000\0000\0001\0010\0004\0000\0000\0000\0265\0034\0014\0002\0000\0000\0000\0013\0111\0104\0101\0124\0170\0332\0143\0374\0377\0037\0000\0003\0003\0002\0000\0357\0243\0127\0031\0000\0000\0000\0000\0111\0105\0116\0104\0256\0102\0140\0202' > pixel.png

pkg_call() {
	# shellcheck disable=SC1091 # The installed app supplies the stock pkg script.
	. "$APPDIR/bin/pkg"
}

check_output() {
	case "$1" in
		numbat) grep -F '7.2' "$1.out";;
		sd) grep -Fx 'alpha gamma' "$1.out";;
		coreutils) grep -Fx 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad  abc.txt' "$1.out";;
		yq) grep -Fx '3' "$1.out";;
		fq) grep -Fx '1' "$1.out";;
		betterleaks) grep -F '"RuleID": "wasm-pkg-fixture"' "$1.out" && grep -F '"Secret": "REDACTED"' "$1.out";;
		*) return 2;;
	esac
}

status=0
for tool do
	case "$tool" in
		numbat|sd|coreutils) package="rust-$tool";;
		yq|fq|betterleaks) package="go-$tool";;
		*) echo "Unknown tool: $tool" >&2; exit 2;;
	esac
	(
		pkg_call install "$package" > "$tool.install" 2>&1
		test -f "$HOME/Documents/.pkg/$package" || exit 1
		test -s "$HOME/Documents/bin/$package.wasm3" || exit 1
		if [ "$engine" = wasm ]; then
			set -- wasm "$HOME/Documents/bin/$package.wasm3"
		else
			set -- "$package"
		fi
		case "$tool" in
			numbat) set -- "$@" -e '3 km / 25 min -> km/h';;
			sd) set -- "$@" beta gamma;;
			coreutils) set -- "$@" sha256sum abc.txt;;
			yq) set -- "$@" '.items[1]' input.yaml;;
			fq) set -- "$@" -d png '.chunks[0].width + 0' pixel.png;;
			betterleaks) set -- "$@" dir --no-banner --no-color --redact --regex-engine stdlib \
				--config scan.toml --report-format json --report-path - --exit-code 7 scan.txt;;
		esac
		# Redirect the actual command, not a shell function: mini lost output through nested functions.
		# Host can subtract the two nanosecond-resolution file mtimes, excluding pkg install.
		: > "$tool.start"
		if [ "$tool" = sd ]; then
			"$@" < input.txt > "$tool.out" 2> "$tool.err"
		else
			"$@" > "$tool.out" 2> "$tool.err"
		fi
		command_status=$?
		: > "$tool.end"
		printf '%s\n' "$command_status" > "$tool.status"
		expected_status=0
		[ "$tool" != betterleaks ] || expected_status=7
		[ "$command_status" -eq "$expected_status" ] && check_output "$tool" > /dev/null
	) || status=1
done
printf '%s\n' "$status" > result
exit "$status"
