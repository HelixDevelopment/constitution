"""pe21_words.py - round-3 fixer, PE-21: how each guard copy splits a command with `<>` / `<&` into words.

Usage: python3 -I pe21_words.py GUARD...   (each GUARD a path to a guard copy)
Loads each guard as a module (it is not run as a hook; nothing is executed) and prints, per text, the word
list its `words_of` returns. The texts are harmless (`sh` with a redirection). A word list that holds `file`
or `0` after `sh` means the guard reads the redirection target as a script operand of `sh`, so a piped
literal is never read as the script. Control texts: `sh 3<>file` and `sh < x` (no space, or a plain `<`),
which every guard reads as `['sh']`; a guard that does not split one of them that way is reported BLIND and
the exit status is 2.
"""
import importlib.util
import os
import sys

TEXTS = ["sh 3<> file", "sh <& 0", "sh 3<>file", "sh < x"]
CONTROLS = ["sh 3<>file", "sh < x"]


def main():
    rc = 0
    for path in sys.argv[1:]:
        name = os.path.basename(path).replace(".py", "").replace("-", "_")
        spec = importlib.util.spec_from_file_location("g_" + name, path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        words = getattr(mod, "words_of")
        for t in TEXTS:
            got = words(t)
            print("%s\t%r\t%r" % (name, t, got))
            if t in CONTROLS and got != ["sh"]:
                print("BLIND: control %r is %r in %s" % (t, got, name))
                rc = 2
    return rc


if __name__ == "__main__":
    sys.exit(main())
