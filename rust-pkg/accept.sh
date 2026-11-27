#!/bin/sh
# Run through a-Shell's public Dash entry point in a disposable app container.
# Usage: dash accept.sh http://CATALOG_HOST:PORT [numbat sd coreutils shellcheck]
if [ "$#" -lt 1 ]; then
	echo 'Usage: dash accept.sh CATALOG_URL [numbat sd coreutils shellcheck]' >&2
	exit 2
fi
export PKG_SERVER="$1"
shift
if [ "$#" -eq 0 ]; then
	set -- numbat sd coreutils
fi

project="$HOME/Documents/wasm-pkg-accept"
mkdir -p "$project" || exit 1
cd "$project" || exit 1
printf 'alpha beta\n' > input.txt
printf '%s' abc > abc.txt
cat > clean.sh <<'SH'
#!/bin/sh
printf '%s\n' "$1"
SH
cat > warning.sh <<'SH'
#!/bin/sh
echo $1
SH

pkg_call() {
	# shellcheck disable=SC1091 # The installed app supplies the stock pkg script.
	. "$APPDIR/bin/pkg"
}

run_one() {
	case "$1" in
		numbat) rust-numbat -e '3 km / 25 min -> km/h';;
		sd) rust-sd beta gamma < input.txt;;
		coreutils) rust-coreutils sha256sum abc.txt;;
		shellcheck) wasm-shellcheck warning.sh;;
		*) return 2;;
	esac
}

check_output() {
	case "$1" in
		numbat) grep -F '7.2' "$1.out";;
		sd) grep -Fx 'alpha gamma' "$1.out";;
		coreutils) grep -Fx 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad  abc.txt' "$1.out";;
		shellcheck) grep -F 'SC2086' "$1.out";;
		*) return 2;;
	esac
}

status=0
for tool do
	case "$tool" in
		numbat|sd|coreutils) package="rust-$tool";;
		shellcheck) package=wasm-shellcheck;;
		*) echo "Unknown tool: $tool" >&2; exit 2;;
	esac
	(
		pkg_call install "$package" > "$tool.install" 2>&1
		test -f "$HOME/Documents/.pkg/$package" || exit 1
		test -s "$HOME/Documents/bin/$package.wasm3" || exit 1
		expected=0
		if [ "$tool" = shellcheck ]; then
			expected=1
			wasm-shellcheck clean.sh > "$tool.clean.out" 2> "$tool.clean.err"
			clean_status=$?
			printf '%s\n' "$clean_status" > "$tool.clean.status"
			[ "$clean_status" -eq 0 ] && [ ! -s "$tool.clean.out" ] && [ ! -s "$tool.clean.err" ] || exit 1
		fi
		# Host can subtract the two nanosecond-resolution file mtimes, excluding pkg install.
		: > "$tool.start"
		run_one "$tool" > "$tool.out" 2> "$tool.err"
		command_status=$?
		: > "$tool.end"
		printf '%s\n' "$command_status" > "$tool.status"
		[ "$command_status" -eq "$expected" ] && check_output "$tool" > /dev/null
	) || status=1
done
printf '%s\n' "$status" > result
exit "$status"
