#!/usr/bin/env bash
# Wrapper: GODOT env var or local tools path
exec "${GODOT:-/home/claude/tools/Godot_v4.5.1-stable_linux.x86_64}" "$@"
