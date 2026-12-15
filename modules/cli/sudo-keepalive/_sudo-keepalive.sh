#!/usr/bin/env bash
# `sudo-keepalive` system binary. refreshes the sudo timestamp every minute so
# long sessions don't keep asking for the password, until ctrl+c or the shell goes away

case "${1:-}" in
  "") ;;
  -h | --help)
    echo "usage: sudo-keepalive   # keep sudo authenticated until ctrl+c or the terminal closes"
    exit 0
    ;;
  *)
    echo "sudo-keepalive: unknown argument $1" >&2
    exit 1
    ;;
esac

sudo -v

# sleep runs as a waited-on child so a signal interrupts the wait at once, and
# the exit trap reaps it. a plain foreground sleep would outlive a `kill <pid>`.
# the sleeper may already be gone when a signal lands right after it finishes, so
# kill's no-such-process error is silenced
sleeper=
trap 'if [ -n "$sleeper" ]; then kill "$sleeper" 2>/dev/null; fi' EXIT
trap 'exit 130' INT
trap 'exit 129' HUP
trap 'exit 143' TERM

echo "sudo-keepalive: holding sudo, ctrl+c to stop" >&2

# a shell killed with SIGKILL sends no hangup to its background jobs, so the
# loop also ends once the shell that started it is gone
while kill -0 "$PPID" 2>/dev/null; do
  sleep 60 &
  sleeper=$!
  wait "$sleeper"
  sleeper=
  # -n so a lapsed timestamp (sudo -k, lost tty) ends the loop instead of
  # leaving a password prompt in a terminal nobody is watching
  if ! sudo -n -v; then
    echo "sudo-keepalive: sudo timestamp lapsed, stopping" >&2
    exit 1
  fi
done
