"""Find the functions of a Lua file, without running it (#1087). Standard library only.

A function's own code leaves out comments, spacing and the code of the functions inside it. The code outside every function is the first
entry, the file's main chunk.
"""
import re

TOKEN = re.compile(r"""--\[(?P<ceq>=*)\[.*?\](?P=ceq)\]|--[^\n]*|\[(?P<eq>=*)\[.*?\](?P=eq)\]|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|[A-Za-z_]\w*|\d[\w.]*|\s+|\.\.\.|\.\.|[<>=~]=|.""", re.S)


class Function:
    empty = False  # nothing between the parameter list and the end. Some tests look for such functions, so they get no marker.

    def __init__(self, line, number=0, outer=None):
        self.line, self.number, self.outer, self.inner, self.own = line, number, outer, [], []
        self.body, self.params = None, 0  # where the code after the parameter list starts, and the tokens of that list


def functions(text):
    """[main chunk, function, ...] in the order they start."""
    main = Function(1)
    main.body = 0
    found, stack, line = [main], [(main, "main")], 1
    for m in TOKEN.finditer(text):
        tok = m.group()
        if tok.isspace() or tok.startswith("--"):
            line += tok.count("\n")
            continue
        current = stack[-1][0]
        if tok == "function":
            current.own.append(tok)
            current.inner.append(Function(line, len(found), current))
            current = current.inner[-1]
            found.append(current)
            stack.append((current, "function"))
            continue
        if tok in ("if", "do"):
            stack.append((current, tok))
        elif tok == "repeat":
            stack.append((current, tok))
        elif tok in ("end", "until"):
            if len(stack) == 1 or (tok == "until") != (stack[-1][1] == "repeat"):
                raise ValueError("line %d: %s closes nothing" % (line, tok))
            closed = stack.pop()
            if closed[1] == "function":
                current.empty = len(current.own) == current.params
                continue
        if current.outer and not current.own and tok != "(":  # a name belongs to the outer function, which stores the new one there
            current.outer.own.append(tok)
            continue
        current.own.append(tok)
        line += tok.count("\n")
        if tok == ")" and current.body is None:
            current.body, current.params = m.end(), len(current.own)
    if len(stack) != 1:
        raise ValueError("a block has no end")
    return found


def instrument(text, first):
    """The text with a marker at the start of each function that has code, on the same line. Function n gets the marker first + n."""
    out, at = [], 0
    for n, f in enumerate(functions(text)):
        if n and not f.empty:
            out += (text[at:f.body], ' (""):_ct(%d); ' % (first + n))
            at = f.body
    if text.startswith("#"):  # a #! line stays first
        return "".join(out) + text[at:]
    return '(""):_ct(%d); ' % first + "".join(out) + text[at:]


def changed(old, new):
    """The functions of the old text whose own code differs in the new one. Functions pair by their place in the outer function. When
    the outer function differs, only that one is listed: nothing inside it can run before it does."""
    out, pairs = [], [(functions(old)[0], functions(new)[0])]
    while pairs:
        a, b = pairs.pop()
        if a.own != b.own:
            out.append(a)
        else:
            pairs += zip(a.inner, b.inner)
    return sorted(out, key=lambda f: f.number)
