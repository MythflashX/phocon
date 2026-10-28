#import "../lib.typ": *

= Defining and Validating Messages <ch-validation>

#step[Goal]
A function, `parse_message`, that turns a raw WebSocket message into a
trustworthy `ButtonMessage`, or raises `ProtocolError` for anything that does
not follow @ch-protocol exactly. Thirty-nine automated tests prove it.

#step[Prerequisites]
- @ch-gamepad completed (tag `m2`): `BUTTON_CODES` exists.
- You have read @ch-protocol.

#step[Concepts]

=== Parse, don't hope

Network data is untrusted. The safest pattern is to convert it, in one
place, from "some bytes" into a small, typed object whose existence proves the
data was valid. Everything after that point works with the typed object and
never looks at raw input again. In Phocon, that object is `ButtonMessage`. If
you hold one, its `name` is one of eight known strings and its `pressed` is a
real `bool`.

=== Allow-lists beat block-lists

We do not try to list _bad_ input. We describe the only _good_ input and reject
everything else. A block-list fails open: a case you forgot gets through. An
allow-list fails closed: a case you forgot is rejected.

=== Python's `bool` trap

In Python, `bool` is a subclass of `int`, so `isinstance(True, int)` is `True`.
The reverse check, `isinstance(1, bool)`, is `False`, so we test for `bool`
specifically. JSON `1` must not be accepted as "pressed", because a client
that sends `1` would also send `2`, and `2` is not a valid key value.

#step[Implementation]

Add a development tool first. `ruff` formats and lints Python code, so the
listings in this book and your files can stay identical:

#src("m3", "receiver/requirements-dev.txt")

Add the ruff configuration to the end of `pyproject.toml`:

#src("m3", "receiver/pyproject.toml", lines: (19, 23))

```sh
pip install -r requirements-dev.txt
ruff format . && ruff check .
```

Now the protocol module:

#src("m3", "receiver/phocon_receiver/protocol.py")

And its tests:

#src("m3", "receiver/tests/test_protocol.py")

#step[Code walkthrough]

/ Lines 15–18: `PROTOCOL_VERSION` names the version of the contract the
  receiver speaks; nothing reads it yet, but it documents which chapter of the
  protocol this file implements. `MAX_MESSAGE_BYTES` is the size limit from
  @ch-protocol.
/ Lines 21–22, `ProtocolError`: A subclass of `ValueError`, so generic error
  handling still works. Its message must never include user input, which is
  why the server can safely send it back to the client.
/ Lines 25–28, `ButtonMessage`: `frozen=True` makes instances immutable and
  gives us `==` for free, which the tests rely on.
/ Lines 33–36: Cheap checks first. A binary frame or an oversized string is
  rejected before we spend time parsing JSON. `len(raw.encode())` counts
  _bytes_, not characters; one emoji is four bytes.
/ Lines 37–40: `json.loads` raises `JSONDecodeError` for malformed text. `from
  None` hides the library's traceback, which contains the raw input, from our
  exception.
/ Lines 41–42: `json.loads` happily returns lists, strings, numbers and
  `None`. Only a JSON object (a Python `dict`) is acceptable.
/ Lines 44–47: The type must be `"button"`, and the set of keys must be exactly
  the three we expect. `set(data) != {…}` catches both missing and extra keys
  in one comparison.
/ Lines 51–52: `isinstance(name, str)` comes first so that an unhashable value
  such as a list never reaches the `in` test. Membership in `BUTTON_CODES` is
  the allow-list from @ch-gamepad.
/ Lines 54–55: The `bool` check described above.
/ Test `button(**fields)`: Builds a valid message and overrides one field, so
  each invalid case differs from a valid one in exactly one way.
/ Test `test_accepts_every_known_button`: Two stacked `parametrize` decorators
  generate all 8 × 2 = 16 combinations.
/ Test `test_rejects_invalid_messages`: Twenty malformed inputs, one test each.
  When one fails, pytest shows exactly which input slipped through.
/ Test `test_error_text_does_not_echo_input`: Pins down the "never repeat the
  input" rule from @ch-protocol.

#step[Execution]

```sh
pytest tests/test_protocol.py -v
```

#step[Expected result]

```output
tests/test_protocol.py::test_accepts_every_known_button[True-a] PASSED
…
tests/test_protocol.py::test_rejects_invalid_messages[not json] PASSED
…
tests/test_protocol.py::test_error_text_does_not_echo_input PASSED
============================== 39 passed in 0.05s ==============================
```

#step[Verification]

Try the parser interactively to build intuition:

```sh
python -c 'from phocon_receiver.protocol import parse_message as p; print(p("{\"type\": \"button\", \"name\": \"up\", \"pressed\": false}"))'
python -c 'from phocon_receiver.protocol import parse_message as p; p("{\"type\": \"button\", \"name\": \"up\", \"pressed\": 1}")'
```

The first prints `ButtonMessage(name='up', pressed=False)`. The second ends
with
`phocon_receiver.protocol.ProtocolError: pressed must be true or false`.

*What these tests prove:* every malformed input we could think of is rejected,
and all sixteen valid messages are accepted. *What they do not prove:* that
the server actually calls the parser before touching the gamepad. The next
chapter's tests cover that.

#step[Troubleshooting]

/ `ImportError: cannot import name 'BUTTON_CODES'`: `gamepad.py` from
  @ch-gamepad is missing or misnamed.
/ A parametrized case fails: Read the bracketed id in the test name. It shows
  the input that was wrongly accepted or rejected.
/ `ruff check` reports `E501 Line too long`: Run `ruff format .` first; it
  re-wraps most long lines automatically.

#step[Checkpoint]
- ☐ `pytest tests/test_protocol.py` reports 39 passed.
- ☐ `ruff check .` reports `All checks passed!`.
