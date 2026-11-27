//go:build wasip1

// WASI Preview 1 exposes streams, not terminal ioctls or Unix job control.
package platform

const IsWindows = false

func GetScreenSize() (int, int)   { return -1, -1 }
func DefaultIsTerminal() bool     { return false }
func DefaultOnSizeChanged(func()) {}

// Readline only calls this from its interactive terminal input loop.
func SuspendProcess() {}
