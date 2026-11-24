zsh_log $0 'Configuring vars'

if which pnpm > /dev/null; then
    PATH=$HOME/.local/share/pnpm/bin:$PATH
fi

PAGER="moor --no-clear-on-exit"
MANPAGER=$PAGER
GIT_PAGER=$PAGER
MOOR_OPTIONS="--no-clear-on-exit"

MANROFFOPT="-c"

PATH=$PATH:$HOME/.cargo/bin
