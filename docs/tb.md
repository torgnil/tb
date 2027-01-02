# tb: language reference and stdlib

Purpose: a concise reference for tb syntax, types, program structure, compile-time vs runtime behavior, and the standard library. Use this as the authoritative quick guide when developing programs in tb.

Checklist
- Program entry point and invocation
- Basic lexical rules and literals
- Types and declarations
- Expressions and operators
- Statements and control flow
- Functions and UFCS sugar
- Arrays, records, maps, enums
- Compile-time vs runtime folding rules
- Standard library function reference

Note: examples use single-quoted strings (tb requires single quotes). All `int` values are 64-bit. Except for test suites, programs must declare an explicit entry point such as `int main(string[] args) { ... }` or `int main(string[] args): ...`.

---

1. Quick start

On Windows x86_64, use the release bundle's `tb.ps1` launcher with MSYS2
CLANG64 to compile and link a native executable. The bundled README lists
the required tools and invocation.

Example program (prints argument count and first user arg if present):

```tb
int main(string[] args):
    print('args: ' + args.length())
    if (args.length() > 1):
        print('first user arg: ' + args[1])
```

Build and invocation details are documented in the repository or release `README.md`. This document focuses on language and standard library behavior.

### Checking a source file

Use the compiler directly to check a program without writing LLVM or
build metadata. In a source checkout, run `bin/tb --check example.tb`.
For a release bundle, run `./tb-ir --check example.tb` on macOS or Linux
or `.\tb.exe --check .\example.tb` on Windows. Success is silent with
exit status 0. On failure the compiler prints its first diagnostic to
stdout and exits with status 1.
This includes the compiler's LLVM generation checks. It does not invoke
clang, link or run the program.

Editors can pass `--check --editor --snapshot buffer.txt example.tb` to the compiler.
The snapshot supplies the main file's text. Imports resolve from the
original file's directory and use saved files. With `--editor`, the first line of an error is
`tb-error LINE COLUMN FILE` followed by the message on subsequent lines.
The filename occupies the rest of the header and can contain spaces.
Lines and UTF-8 byte columns start at 1. Errors without a location
use `tb-error 0 0`. Check mode rejects output paths and `--profile-phases`.

### Writing tests

Put top-level test blocks in a separate file such as `math_tests.tb`.
Build it like any other program and run the resulting executable.
From the repository root, use `./tb.sh math_tests.tb` followed by `./math_tests`.
In the macOS and Linux bundles use `./tb math_tests.tb` for the build.
On Windows use `.\tb.ps1 .\math_tests.tb` and run `.\math_tests.exe`.

```tb
test 'sum of integers':
    int[] numbers = [2, 3]
    assert(numbers.sum() == 5)

test 'empty sum' {
    int[] numbers = [];
    assert(numbers.sum() == 0);
}
```

The compiler supplies `main` when it sees a test block. Do not define your own
`main` in the suite or its imports. Tests run in declaration order after
import expansion. Each has separate locals and shares program globals.
Inside a test, `assert(condition)` evaluates its boolean condition once.
A false condition throws an assertion failure with the source file, line
and column. An uncaught exception fails that test and the runner continues
with the next one. The runner prints each result and a summary, then exits
with status 0 on success or 1 if any test failed.

2. Lexical rules

- Strings: single quotes only. Example: `'hello'`.
- String literals live for the duration of the program and can be stored in containers or passed to and returned from functions.
- Supported string escapes inside single-quoted strings:
  - `\\`
  - `\'`
  - `\n`
  - `\r`
  - `\t`
- Single-quoted strings may span multiple lines; embedded literal newlines and indentation are preserved verbatim.
- Integers: sequences of digits, e.g. `123` (64-bit `int`).
- Num literals: represented internally as `value` + `scale` (fixed-point style); syntax uses decimal form like `12.34` where supported.
- Identifiers: letters, digits and `_`, not starting with a digit.
- Comments: `#` line comments and `/* ... */` block comments. Delimiters and quotes after `#` are comment text and do not affect strings or block comments; `#` inside a string or block comment remains part of that content.
- Every token carries `type`, `value`, `line`, and `column`; lexer errors report exact line/column.

3. Program structure and entry point

- Declare `int main()` or `int main(string[] args)` using braces or indentation. Test suites generate their own entry point.
- `args[0]` is the executable path from the generated `main(argc, argv)` wrapper. User-supplied CLI arguments start at `args[1]`.
- The entry wrapper copies process arguments into the `string[]` binding; the native backend releases that owned array and its copied strings when `main` returns normally.
- There is currently no built-in “user args only” helper; use manual indexing/slicing patterns or helpers such as `has_flag(args, '--flag')` and `option_value(args, '--opt')` on the full `args` array.
- Top-level variable declarations are allowed, including `const` globals; they run in the generated entry wrapper.
- Known scalar global initializers and simple assignments validate matching `int`, `bool`, `num`, and `string` types before LLVM generation. An `int` may initialize or replace a `num`; const qualifiers and the existing exception/enum string representation are normalized, and unknown source types remain deferred. A mismatch reports the global name and expected/actual scalar types.
- A global `num` may be initialized by a decimal literal such as `num RATE = 1.25` or an integer literal such as `num COUNT = 5`. Decimal literals keep their written scale; integer literals use scale zero. Runtime initializers remain supported.
- Global record constructor fields may use expressions, including named
  constants and arithmetic. When those fields need evaluation, the constructor
  runs in the normal global initialization order before `main`.
- Top-level executable statements are rejected: executable code belongs inside `main` or other functions.

Imports are expanded relative to the importing source file. A bare name
such as `import helper;` selects a built-in module or a sibling `helper.tb`.
Use a single-quoted relative path to select a file explicitly, for example
`import '../shared/helper.tb';` or `import './json.tb';`. Include the `.tb`
extension and use forward slashes on every platform. Spaces are allowed.
Absolute paths, drive names, backslashes and embedded quotes are rejected.
Each imported file resolves its own imports relative to its directory.
Paths that differ only by `.` or redundant directory steps are loaded once.

Unmarked top-level
functions remain public and are visible through transitive imports. Prefix an
ordinary top-level function with `private` to restrict it to its declaring
source file; use `private cached` for a cached function. The declaring file can
use either form before or after its declaration, including from global
initializers. A local private function takes precedence over a
visible public function or builtin with the same name. Other files cannot call
or use it as a callback, even if they import the declaring file indirectly.
Prefix an initialized top-level global with `private` to keep module state
local: `private int count = 0` or `private const int LIMIT = 32`. Functions and
other global initializers in that source file can read or update it. Private
globals are initialized once in expanded source order. An imported module
cannot read or update them, including through a transitive import; a
same-spelled public global remains visible, and locals and parameters shadow
globals as usual. Private global names may repeat in different files, but not
within one file, and a private global cannot share a name with a public global
in its file. A module may declare a private record with `private record Name(...)`.
It may also declare a private enum with `private enum Name { ... }`. Their types,
constructors, and enum members are available only in the declaring source file;
another file may use the module's public functions without naming private types.
A private record does not hide a same-named public record or enum, or a private
enum declared in the other file. Within its own file the private record takes
precedence. A private enum likewise does not hide a same-named public record
or enum in another file; its own file uses the private enum.
Lambda parameter types follow the same visibility rules, including both
parameters of an inline comparator. For example, a file declaring
`private record Item(int value);` can sort its own `Item[]` with
`items.sort((Item a, Item b) -> b.value - a.value)`. Importing that file
does not make its private `Item` available to a caller's comparator.
Private records and enums cannot appear in public function signatures, globals,
or record fields.
Private cached functions keep the existing parameter and return restrictions
of cached functions. Private `main` remains unsupported. An ordinary function
may declare a noncached local helper directly in its body:

```tb
int main():
    int offset = 5
    int add_offset(int value):
        return value + offset
    print(add_offset(5))
    return 0
```

The local helper can call itself and sibling local helpers, and its name is
visible throughout the enclosing function body. It can use its own parameters
and locals plus module-visible names. A helper can read enclosing parameters
and direct-body locals of the following types, including const bindings.

- `int`, `bool`, and `string`
- Arrays and two-dimensional grids of those types
- Maps and sets

Each call uses the current values. Collections are borrowed, so changes
or reassignment by the caller are visible to later calls. The helper's own
parameters and locals shadow outer names. Recursive and sibling calls
forward the captures.

Captures follow the rules for const parameters. A helper cannot reassign
a capture, write an element, or call a mutating operation such as
`visited.add(id)` or `counts.get_or_insert(id, 0)`.

```tb
int main():
    set<int> visited = {1}
    map<int, int> costs = {1: 5, 2: 8}

    int cost(int id):
        if (visited.contains(id)):
            return costs[id]
        return 0

    print(cost(2))  # 0
    visited.add(2)
    print(cost(2))  # 8
    return 0
```

Other managed captures are not supported. A helper whose
name is shadowed by an enclosing local cannot read that local in place of a
same-named global. Local function declarations inside deeper blocks, local
`cached` functions, and local function values or callbacks are not supported.
Repeated and diamond imports load a lexically normalized path once; an active
import cycle is a compiler error.

4. Types

- int — 64-bit signed integer.
- byte — unsigned integer from 0 through 255. Use `n.to_byte()` to narrow an
  integer and `b.to_int()` before arithmetic. Out-of-range conversion raises
  `byte: value outside 0..255` without wrapping.
  - `byte[]` stores one byte per element. Convert an `int[]` with
    `.to_bytes()` (checks every element) and convert back with `.to_ints()`.
    Both conversions produce independent arrays.
  - Use `byte[] data = [0, 128, 255].to_bytes()` or `byte[] data = []`.
    Indexed writes and `push` take a byte, for example `data[0] = 13.to_byte()`.
    Indexing and iteration yield bytes. Slices and `copy()` are independent.
  - Byte arrays support equality, `length`, `is_empty`, `extend`, `+=`, `clear`,
    `fill`, `insert`, `remove_at`, `reverse`, `last`, `pop`, `contains`, `in`, `index_of`, and integer `sum`.
    Use `.to_ints()` for other integer array operations.
- void — no return value; valid for function return types such as `void log(string s) { ... }`.
- num — fixed-point numeric type (decimal stored as integer value + scale).
- Numeric comparisons (`==`, `!=`, `<`, `<=`, `>`, `>=`) compare the represented decimal values exactly across scales. `min` and `max` use the same comparison and preserve the selected operand's scale; equal values select the right operand.
- string — immutable text value (single-quoted literal). String indexing reads an element. To change the text, build a new string and assign it to the binding.
- bool — compile-time and runtime boolean values (`true`, `false`).
- file — runtime file handle produced by `open(...)`.
- T[] — arrays of T (e.g. `string[]`, `int[]`, `string[][]`).
- map<K, V> — use `{}` or `{'key': value}` in a typed context such as `map<string, int> counts = {};`.
  - `map<int, set<int>>` stores a set of unique integers per key. A literal,
    assignment or map copy takes an independent snapshot of each set. Reading
    `graph[id]` returns a copy, or an empty set without inserting a missing key.
    To change the stored set directly, use `graph.get_or_insert(id, {}).add(neighbor)`.
    For example, adding the same neighbor twice leaves one edge. Replacing
    `graph[id]` leaves any previously read sets unchanged.
  - `map<bool, int>` and `map<num, int>` support counts keyed by boolean or
    decimal values. Their `keys()` and `values()` arrays use insertion order.
    Numerically equal keys such as `1.50` and `1.5` share a count, retaining
    the first key's scale. Lookup and insertion scan the keys linearly.
  - Maps with declared record keys support `int`, `bool` and `string` values.
    Key fields can be integers,
    booleans, strings, or nested records of the same kinds. Equality and hashing use
    field values. Insertion snapshots the key, and `keys()` and iteration
    yield independent keys in insertion order. For example, calling
    `labels.entries()` on a `map<Pos, string>` returns an independent
    `Entry<Pos, string>[]` in insertion order. Replacing a value keeps its
    position and leaves earlier snapshots unchanged.
  - `counts.entries()` returns a snapshot of type `Entry<K, V>[]`. Both `Entry<K, V>` and `.entries()` are built in. Each record keeps its typed `key` and `value` together during sorting or reversal. For example, a `map<string, int[]>` produces `Entry<string, int[]>[]`. String and array keys follow insertion order. Integer keys follow `int_keys()` order.
  - The native backend also supports `int`, `string`, and `int[]` keys, plus direct `int[][]` keys with `bool`, `int`, `string`, `bool[]`, `int[]`, or `string[]` values. `map<int[], bool>`, `map<int[], int>`, `map<int[], string>`, `map<int[], bool[]>`, `map<int[], int[]>`, and `map<int[], string[]>` compare keys by length and ordered signed integer elements. `map<int[][], bool>`, `map<int[][], int>`, `map<int[][], string>`, `map<int[][], bool[]>`, `map<int[][], int[]>`, and `map<int[][], string[]>` compare keys by ordered deep integer contents. The map stores an independent snapshot of each inserted key; later changes to the source array or rows do not change the stored key. Duplicate keys replace the value and keep the first key's insertion position. Direct `int[]` key maps support indexing, membership, copying, and `keys()` snapshots; direct `int[][]` key maps support indexing, membership, and copying. `map<int[], bool>` stores primitive boolean values and `values()` returns an independent `bool[]` snapshot. `map<int[][], int>` returns an independent ordered `int[]` snapshot from `values()`, `map<int[][], int[]>` returns an ordered independent `int[][]` snapshot, `map<int[][], string[]>` returns an ordered independent `string[][]` snapshot, and `map<int[][], bool[]>` returns an ordered independent `bool[][]` snapshot. `map<int[], string>` and `map<int[][], string>` retain managed borrowed strings, copy unmanaged borrowed text, and transfer owned string temporaries; replacement prepares the new value before releasing the previous one. `map<int[], bool[]>`, `map<int[], int[]>`, `map<int[], string[]>`, `map<int[][], int[]>`, and `map<int[][], string[]>` copy borrowed rows when stored, transfer owned rows, and return an owned independent row snapshot on indexed reads. A missing array-valued read returns a new empty owned row; changing that array does not insert a key, so use `contains` to distinguish a missing key. A missing direct string read returns the existing null string value; use `contains` to distinguish a missing key from a stored empty string. Indexed `+=` on direct array-key string-valued maps accepts a string or integer right-hand side and treats a missing value as empty text. Its old value is retained before the right-hand side runs, so that side may safely replace the same entry. A bare empty `[]` used directly as a key in indexing, membership, `contains`, or a typed map literal receives the appropriate `int[]` or `int[][]` key type in the matching direct map context. `keys()` returns an owned `int[][]` snapshot for `int[]` keys; it is not supported for `int[][]` keys because the language cannot represent the required `int[][][]` result. `values()` returns ordered snapshots for `map<int[], int[]>` and `map<int[][], int[]>` (`int[][]`), `map<int[], bool[]>` and `map<int[][], bool[]>` (`bool[][]`), `map<int[], string[]>` and `map<int[][], string[]>` (`string[][]`); every row is an independent copy. The `bool[][]` result supports local and global bindings or function return, length and `is_empty` queries, row indexing and boolean indexing/assignment. Function parameters borrow the grid: mutations affect the caller, callees do not free the parameter, and returning a parameter creates an independent deep snapshot. Owned temporary arguments are released after a normal helper call. Record fields are supported. These array-key map forms are supported as direct bindings, globals, function types, or record fields. Some nested combinations are accepted by existing generic map handling, but arbitrary nesting is not guaranteed; thread-pool transfer remains unsupported. Global maps follow process-lifetime retention, including replacement.
  - A scalar integer-backed enum used as a map key or value has the same `int` representation as an ordinary integer, so enum maps interoperate with maps that use the equivalent `int` type. One- and two-dimensional integer-backed enum arrays are supported as map values using the existing `int[]` and `int[][]` representations. One-dimensional enum arrays can also be keys in the direct `map<Opcode[], bool>`, `map<Opcode[], int>`, `map<Opcode[], string>`, `map<Opcode[], bool[]>`, `map<Opcode[], int[]>`, and `map<Opcode[], string[]>` forms. Two-dimensional enum arrays can be keys in direct `map<Opcode[][], bool>`, `map<Opcode[][], int>`, `map<Opcode[][], string>`, `map<Opcode[][], bool[]>`, `map<Opcode[][], int[]>`, and `map<Opcode[][], string[]>` forms; `map<int[][], bool>`, `map<int[][], int>`, `map<int[][], string>`, `map<int[][], bool[]>`, `map<int[][], int[]>`, `map<int[][], string[]>`, `map<Opcode[][], bool>`, `map<Opcode[][], int>`, `map<Opcode[][], string>`, `map<Opcode[][], bool[]>`, `map<Opcode[][], int[]>`, and `map<Opcode[][], string[]>` keys use deep content equality and snapshot the outer array and each non-null row when stored, so later source mutation does not change a key. Null rows compare equal only to null rows and differ from empty rows. Integer and enum array keys with equal contents address the same entry. Other value types, nested maps, and deeper-rank array keys remain unsupported. These rules apply to local and global bindings, function parameters and results, and direct record fields. Map subscript reads and writes require the key expression to match `K`; assignments require the stored expression to match `V`. A bare empty `[]` assigned to an array-valued map value receives the array type from the target, including integer-backed enum arrays. A bare empty `{}` assigned to a map value receives that map type from the target. Empty rows inside a map literal receive the appropriate array type, including normalized `int[]` rows inside a `Code[][]` value, when the literal initializes or reassigns a typed map, initializes or replaces a matching record map field, or is returned directly from a function declared to return the corresponding map type. This applies to local and global declarations, including const maps. Const string and integer keys and const stored values use their underlying types for matching. Const maps support reads but cannot be mutated.
  - Native array bindings require matching known types when initialized or reassigned, including mutable parameters and globals. Top-level `const` is ignored for matching, integer-backed enum arrays use their integer representation, and supported empty array literals receive their existing context. Unknown types remain deferred. For example, an `int[]` binding cannot take a `bool[]` value.
- A known map used to initialize or reassign a map binding must have the same complete normalized type, including key, value, nested container, array rank, and declared record identity. A top-level `const` qualifier is ignored. This applies to local and global bindings and mutable parameters; an unknown type remains deferred. Empty maps and supported empty map-literal rows first receive their existing target context, then undergo the same type check. For example, `map<int, int> numbers = source;` rejects a known `map<int, string>` source.
  - Native maps copy string keys on insertion, so keys remain valid if their source strings change or leave scope. A string used as both a key and a value keeps an independent map-owned reference for each role.
  - Array-key maps preserve insertion order for supported `values()` snapshots. `keys()` returns `int[][]` with copied rows for `int[]` keys; it is unsupported for `int[][]` keys. `values()` returns `bool[]` for `map<int[], bool>`, `int[]` for `map<int[], int>` and `map<int[][], int>`, `string[]` for `map<int[], string>` and `map<int[][], string>`, `int[][]` for `map<int[], int[]>` and `map<int[][], int[]>`, `bool[][]` for `map<int[], bool[]>` and `map<int[][], bool[]>`, and `string[][]` for `map<int[], string[]>` and `map<int[][], string[]>`. Indexed array-valued reads and `values()` return independent owned rows; mutating a returned row or array does not change the map. Global array-key maps and their replaced values follow the process-lifetime global ownership model and remain allocated until process exit.
  - For array-key indexed assignment, the target key is snapshotted before the right-hand side runs. If that expression throws, the snapshot is released and the original exception is propagated to the active handler.
  - Owned string temporaries used as subscript keys are released after reads and writes. Compound updates keep an owned key alive through the read and final write, then release it once.
  - For deep integer-grid keys, `map<int[][], bool>.values()` returns an
    independent `bool[]` in insertion order, `map<int[][], int>.values()`
    returns an independent `int[]`, and `map<int[][], string>.values()` returns
    an independent ordered `string[]` snapshot. String values retain managed
    borrowed strings, copy unmanaged borrowed text, and transfer owned values;
    indexed `+=` accepts strings or integers and preserves the old value while
    the right-hand side runs. `map<int[][], int[]>.values()` returns
    independent `int[]` rows in an ordered `int[][]`, and
    `map<int[][], bool[]>.values()` returns independent `bool[]` rows in an
    ordered `bool[][]`. Later map mutations do not change a snapshot, and
    mutating the snapshot does not change the map.
    `keys()` remains unsupported for these map key types.
  - `map<int[][], bool[]>` copies borrowed rows when stored, transfers owned
    rows, and returns independent owned rows on indexed reads. A missing read
    returns a new empty row without inserting a key; use `contains` to tell a
    missing key from a stored empty row. Equal keys replace the row while
    retaining the first insertion position. The integer-backed enum form has
    the same behavior.
  - `map<int[][], int[]>` copies borrowed path rows when stored, transfers owned
    rows, and returns independent owned rows on indexed reads. A missing read
    returns a new empty row without inserting a key; equal keys replace the row
    while retaining the first insertion position. `values()` returns an ordered
    `int[][]` snapshot with independent rows; integer-backed enum keys use the
    same behavior.
- record — user-defined record types with named fields.
- enum — named constants.

Enums whose members all have explicit signed decimal integer values are
integer-backed, for example `enum Opcode { CHAR = 1, ANY = 2 }`. Each value
must fit a signed 64-bit `int`; duplicate numeric values may be used as aliases,
but duplicate member names are rejected. Explicit and unassigned members may
not be mixed. Integer enum members and scalar bindings use the `int`
representation, including for arguments, returns, arithmetic, and `switch`;
this does not add nominal type checking or restrict assignments to declared
members. Integer enum members can be used in `int[]` arrays. Integer-backed
enum fields in records use the same `int` representation and assignment rules,
including in nested records and records with managed fields. A one-dimensional
`Code[]` uses the same representation and behavior as `int[]`: it supports
locals, globals, const bindings, function parameters and results, direct record
fields, indexing, iteration, and mutation. A two-dimensional `Code[][]` uses
the same representation and behavior as `int[][]` in these contexts. Integer
enum values and ordinary integers can be mixed in these arrays because enum
names are not nominally checked. Scalar integer-backed enum map keys and values
use the same `int` map representation and can interoperate with equivalent
integer maps. A
one-dimensional integer-backed enum array may be stored as a map value and
uses the existing `int[]` representation, including recursively inside nested
map values. A two-dimensional integer-backed enum array may also be stored as a
map value and uses the existing `int[][]` representation, including recursively
inside nested map values. It may also be used as a key for direct maps with
`bool`, `int`, or `bool[]` values: `map<Code[][], bool>`,
`map<Code[][], int>`, and `map<Code[][], bool[]>` (normalized to
`map<int[][], bool>`, `map<int[][], int>`, and `map<int[][], bool[]>`), with
the structural snapshot behavior described above. Other value types, nested maps,
and deeper-rank enum-array keys remain unsupported. Bare enums continue to use
their existing string representation.

String-backed enum values use their string representation in named function parameters and
returns. A returned enum call can be printed, compared with an enum member,
passed to a string helper, or used with string methods; helper functions may
forward enum values through additional returns. `const EnumName` bindings use
the same string representation while preserving the const qualifier, so they
can be forwarded to string helpers without becoming assignable. Enum locals use
the existing string-local ownership and normal-exit cleanup rules. Their
dynamic string values are released with other managed locals after a normal
function exit. Assigning a dynamic enum value to a global preserves a borrowed
string value before its local source is cleaned up; an owned string value keeps
its existing transfer behavior. Global storage keeps its existing process
lifetime and replacement behavior. Enum values do not gain nominal type
checking at calls.

String-backed enum fields in records use the same `string` representation and
ownership behavior as ordinary string fields, including when nested in another
record or returned from a function. This support covers direct record fields;
enum composite types retain their existing behavior. Static global record
initializers accept either a string literal or a string-backed enum member for
such a field, including in nested records. The enum member reuses its static
string storage, while ordinary string fields retain their existing literal
storage behavior.

5. Declarations

- Private ordinary top-level function:

  `private int parse_helper(string text) { ... }`

  Private functions are visible only in their declaring source file. Imports
  expose only unmarked public functions; see the module rules above.

- Variable declaration (typed):

  `int x = 1;`

  `string s = 'hello';`

- Local declarations with inferred types

  ```tb
  const row = 'abc'
  const width = row.length()
  var total = 0
  for (var i = 0; i < width; i += 1):
      total += i
  ```

  The initializer determines the type once. Here `total` is a mutable
  `int` and `width` follows the same rules as `const int width`. Later
  assignments must match the inferred type. Give an explicit type when
  the initializer alone is ambiguous, as in `int[] ids = []` or
  `map<string, int> counts = {}`. Globals, function parameters and
  function results still require explicit types.

Ordinary function locals have lexical scope. A declaration becomes visible after
its initializer, so an inner `int value = value + 1` reads the previously visible
`value`. Inner blocks may shadow locals, parameters, or globals with a different
type or `const` qualifier; assignments use the nearest visible binding, and the
outer binding remains available afterward. Branches, loop bodies, switch cases,
and try/catch bodies have separate scopes. A C-style for initializer is visible
in its condition, update, and body; a foreach iterator is visible only in its body,
and its iterable is evaluated before the iterator is introduced. Repeating a
declaration in the same block introduces a new binding for subsequent statements.
Submitted lambdas keep unique declaration names inside each worker; enclosing
captures resolve to the nearest binding visible when submission occurs.

- Immutable variable declaration:

  `const int answer = 42;`

  `const string greeting = 'hello';`

  `const` bindings are compile-time enforced. Reassignment such as `answer = 7;` fails at compile time. Direct mutation through a const array, set, or record binding such as `nums.push(3);`, `nums[0] = 1;`, or `point.x = 2;` also fails at compile time. Const controls mutation permission, not ownership: runtime-managed const locals are released with other function locals on normal function exit, and returning a const string preserves its value before that cleanup.
  A record can declare type parameters, for example `record Box<T>(T item);`.
  Supply the concrete types in declarations and constructors, as in
  `Box<int> result = Box<int>(3);`. Each specialization has its own record
  type and can be used as an array element or a typed lambda parameter.
  A record constructor may share a name with a mutating builtin, such as `record pop(bool[] flags);`; passing a const array to that constructor is accepted and the record receives its normal array snapshot. The collision does not affect UFCS dispatch: `flags.pop()` and `words.pop()` still remove and return the last boolean or string, while `pop(flags)` constructs the record. A user-defined function named `pop` keeps its normal precedence.
  By convention, fixed configuration values and named constants use `UPPER_CASE`.

- Generic functions

  Ordinary top-level functions can declare type parameters after the name.
  Direct calls and UFCS infer them from the arguments.

  ```tb
  T first<T>(const T[] items):
      return items[0]

  T[] every_other<T>(const T[] items):
      T[] result = []
      for (int i = 0; i < items.length(); i += 2):
          result.push(items[i])
      return result

  int main():
      print(first([3, 5]))                   # 3
      print(['red', 'blue'].first())         # red
      print([1, 2, 3, 4].every_other())      # [1, 3]
      return 0
  ```

  A parameter can stand for a concrete value type, including a record, or
  occur inside an array, map or set type. For example,
  `V lookup<K, V>(const map<K, V> values, K key)` infers both types from
  the map and checks that the key agrees. Each type parameter must be
  inferable from arguments. A bare `[]` alone supplies no element type.
  Give empty arrays a type before calling `first` or similar functions.
  Ordinary bounds checks still apply.

  The compiler generates one function per concrete type combination and
  checks operations in the specialized body. For example, subtraction
  requires numeric operands. Use a distinct function name for each template.
  Explicit type arguments at call sites, generic overloads, and local,
  private or cached generic functions are outside this initial support.

- Typed tuples and multiple return values

  A tuple groups two or more values in order. A function can return both
  answers in one call. Access the elements with `item1`, `item2` and so on.

  ```tb
  (int, int) solve(string[] lines):
      int[] values = lines.map(line -> line.to_int())
      return (values.sum(), values.product())

  int main():
      const answers = solve(['2', '3'])
      print(answers.item1)  # 5
      print(answers.item2)  # 6
      print(answers)        # (5, 6)
      return 0
  ```

  The number, order and types of the elements must match. For example,
  `(string, int) entry = ('red', 3)` can be passed to a parameter declared
  as `(string, int) entry`. Each expression in a tuple literal must have a
  known type. Bind an empty array to a typed local before using it as an
  element. Parentheses around a single expression still group that expression.
  Tuples use the same storage and ownership rules as records.

- Unpacking local declarations

  ```tb
  const (total, product) = solve(['2', '3'])
  var (left, right) = [10, 20]
  left += 1
  const (key, value) = counts.entries()[0]
  ```

  Use distinct names inside the parentheses. Each name gets the type of its
  element. Use `const` for read-only bindings or `var` for mutable ones.
  Tuples and arrays unpack in order. Records unpack in field declaration
  order, so a map entry yields its key followed by its value.

  The initializer runs once, before any of the new names enter scope.
  The number of values must match exactly. A mismatch in a tuple, record
  or array literal is a compile-time error. Other arrays are checked at
  runtime before binding any elements. For example, unpacking three values
  into two names throws `unpacking expected 2 values`. Patterns are flat
  and supported in local declarations and ordinary foreach loops.

- Record declaration (example):

  `record Point(int x, int y);`

  Constructor syntax: `Point(1, 2)` creates a record instance (lowered to heap-allocated record when needed).
  Known constructor arguments must match their declared field types, including
  array rank and nominal record identity. Const-qualified values are accepted,
  and empty array or map literals keep their field-provided type context. A
  declared named function takes precedence over a same-name record in direct
  calls; builtin dispatch keeps its existing precedence rules.

- Function declaration (typed):

  `int add(int a, int b): return a + b`

  Public top-level functions can share a name if their parameter types or
  argument counts differ. Direct calls and UFCS use the same overloads.
  The receiver is the first argument.

  ```tb
  record Pos(int r, int c)

  int solve(Pos p, string[] rows):
      return p.r + p.c + rows.length()

  int solve(Pos[] points, string[] rows):
      int total = 0
      for (Pos p : points):
          total += p.solve(rows)
      return total
  ```

  For a `Pos[] points`, both `solve(points, rows)` and `points.solve(rows)`
  select the second function. Parameter names, `const` and return types
  do not distinguish overloads. Enum types use their underlying types.
  An empty array literal can take its type from a unique matching signature.
  If both `size(int[])` and `size(string[])` exist, `size([])` is ambiguous.
  Declare a typed array first to select one.

  Overloading applies to named calls. Use distinct names for callbacks,
  private functions in one file, local functions and the program entry point.
  Builtins retain their existing priority. For example, `text.length()`
  uses the native string operation even when `length(string)` is declared.

  When an explicit return value has a known type, it must match the declared
  function return type after `const` and enum normalization. A mismatch reports
  the function name, expected type, and actual type before LLVM is emitted. For
  example, `int invalid(): return true` is rejected. Empty array and map
  literals keep the declared function return type as context when supported.

  Named function parameters may be declared `const`, for example
  `int increment(const int value): return value + 1`. A const parameter cannot
  be reassigned or mutated through that binding, following the same rules as a
  const local. The qualifier applies to the parameter binding; it does not
  make referenced values deeply immutable. Callers may pass mutable values and
  keep using them normally after the call. Lambda parameter syntax does not
  currently accept `const`.

  At direct and UFCS calls that resolve to a named tb function, array arguments
  must match the declared parameter array type, including element record and
  nesting depth. Const qualifiers are ignored for this check. A typed empty
  array variable is checked like any other array. In a direct named call, a
  bare empty array literal such as `count_words([])` gets its type from a
  declared `int[]`, `bool[]`, `string[]`, `int[][]`, or `string[][]` parameter,
  including nested empty rows such as `count_rows([[]])`. A one-dimensional
  array of a declared record type also gets context from a matching named
  parameter. Populated literals still need matching element types and nesting
  depth. The same empty-literal context is available for unambiguous UFCS calls
  to named tb functions, with the receiver checked as the first parameter,
  including one-dimensional record arrays.
  When a named function shares a builtin name, a matching signature can
  supply the array type before dispatch. For example, with a declared
  `int last(string[] values)`, both `last([])` and `[].last()` infer
  `string[]`. A typed `int[]` can still use the builtin `last()`.
  The argument count and all other argument types must match. Multiple
  matching overloads remain ambiguous. UFCS calls sharing a record name
  are excluded from this inference. Nested record-array ranks still do not receive
  empty-literal argument context; builtin and record-constructor dispatch
  retain their existing behavior.

  Resolved direct and UFCS calls to named tb functions require exactly the
  declared number of arguments. A UFCS receiver counts as the first argument.
  A mismatch is reported before argument type checks, for example
  `call combine expects 2 arguments, got 1`.

  For an argument type mismatch, the compiler points to the source token
  when available. A UFCS receiver is argument 1, so a mismatch in
  `value.scale(factor)` at argument 2 highlights `factor`. For an indexed
  binding or field the diagnostic points to its base name. For a populated
  array literal it can point to the first element.

  At those same resolved direct and UFCS calls, when both an argument and its
  parameter normalize to primitive scalar types (`int`, `bool`, `num`, or
  `string`), their types must match exactly. Const qualifiers are ignored.
  Enum values keep their existing `string` representation for this check;
  this rule does not add nominal enum checking. Other non-scalar argument pairs
  retain their existing behavior, except that if either side is a record, both
  sides must name the declared record type, even when two records have identical
  fields. If either side is a map, both sides must have the same complete
  normalized map type, including key type and nested value type. Const
  qualifiers are ignored, but maps cannot be passed where a non-map parameter
  is declared or vice versa.

  Future arguments at those calls must also match exactly. If either the
  argument or parameter is a known `future<...>` type, both must be futures
  with the same result type, such as `future<int>` or `future<int[]>`.
  Qualifiers are ignored. Unknown or untyped arguments keep their existing
  handling.

  Set arguments at those calls must match the same complete normalized
  `set<T>` type. This checks the item type, including declared record identity,
  and rejects passing a set where a non-set parameter is declared or vice
  versa. Const qualifiers are ignored, and unknown or untyped arguments keep
  their existing handling.

  `file` and `thread_pool` arguments at those calls must also match exactly:
  a file handle cannot be passed as a pool or as an ordinary value, and a pool
  cannot be passed as a file or as an ordinary value. Const qualifiers are
  ignored, and unknown or untyped arguments keep their existing handling.

- Cached function declaration:

  `cached int fib(int n): ...`

  A cached function can return `int`, `bool` or `set<int>`. Its arguments
  can be one or more integers, a single string, or a single nonempty
  record whose fields are all integers. For example, `cached int paths(int
  row, int column)` stores a separate result for each ordered pair.

  Each function uses a native map with room for up to 65,536 entries.
  String keys compare by content. Multiple integers and record fields
  form an ordered key that compares all 64 bits of every component.
  Cached sets are private snapshots retained for the lifetime of the
  program. Each call returns an independent mutable set.

  Cache tables are synchronized across workers. The function body runs outside
  the cache lock, so recursive calls and exceptions remain supported.
  Simultaneous misses may evaluate the body more than once. A full table
  evaluates missing keys without storing them.

The compiler reports the source file, line, and column for undeclared names,
type mismatches in declarations and assignments, indexed writes to strings,
and non-boolean loop and branch conditions. It also locates common index type
errors, invalid receivers for `to_int()` and `to_num()`, and incorrect
argument types in `substring` and `split` calls and the string methods
`char_at`, `replace`, `contains`, `index_of`, `starts_with`, `starts_with_at`,
and `ends_with`. When the compiler can identify a single-line argument
token, it marks its first character with `^` and the rest with `~`. Lexer and parser
errors on source tokens use the original file and position, including in
imported modules. When source text is available, the diagnostic shows the line
and a caret. File paths within the entry file's directory are displayed
relative to that directory.

6. Expressions and operators

- Arithmetic: `+`, `-`, `*`, `/`, `%`. Unary `-` accepts `int` and `num` values, including `const` values, and preserves the operand type.
- Known operands for binary `+`, `-`, `*`, and `/` are checked before LLVM generation. Numeric arithmetic accepts `int` and `num` pairs; `+` also concatenates `string` with `string` or `int` in either order. Two records can use a matching binary overload as shown below. Other known operand pairs receive a compiler diagnostic. An operand whose type is still unknown keeps the existing deferred behavior.
- Declare binary `+` or `-` for two records with a top-level function. The result can be any declared record type. Matching uses the exact operand types in order. Swapping the operands requires a separate declaration. Neither the result type nor `const` alone distinguishes overloads. Normal precedence and function argument rules apply. These declarations cannot be private or cached and do not define compound assignments.

  ```tb
  record Point(int x, int y)
  record Step(int dx, int dy)

  Point operator +(Point p, Step delta):
      return Point(p.x + delta.dx, p.y + delta.dy)

  int main():
      Point current = Point(2, 4)
      Step direction = Step(1, -1)
      print(current + direction)  # Point(x=3, y=3)
      return 0
  ```

- Integer `%`, `&`, `|`, `^`, `<<`, and `>>` require `int` operands when their types are known; `const int` operands use their underlying `int` type. Other known types, including `num` values with scale zero, are rejected. The same rule applies to ordinary compound assignments such as `values[0] ^= mask` and `point.value %= divisor`.
- Integer `/` and `%` use signed truncating division. Division rounds toward zero, and the remainder keeps the sign of the left operand. Examples: `(0 - 5) / 3` is `-1`, `(0 - 5) % 3` is `-2`, `5 % (0 - 3)` is `2`, and `(0 - 5) % (0 - 3)` is `-2`. A zero divisor, or `INT64_MIN` divided or remaindered by `-1`, aborts the process. Integer remainder with a zero divisor prints `integer remainder by zero` to standard output before aborting. The same rule applies in integer-array `map` operations; an empty source array performs no element operation.
- Compile-time `num` arithmetic keeps the highest operand precision for `+`, `-`, `*`, and `/`. For example, `1.5 + 2.50` yields `4.00`, `2.50 * 1.5` yields `3.75`, and `2.50 / 1.5` yields `1.67`.
- Bitwise integers: `&`, `|`, `^`, `<<`, `>>`.
- Integer shifts require a non-negative shift count; a negative runtime count aborts. Counts `>= 64` shift all bits out: `x << 64` becomes `0`, and `x >> 64` becomes `0` for non-negative `x` or `-1` for negative `x`.
- Comparison: `==`, `!=`, `<`, `<=`, `>`, `>=`.
- `==` compares matching `int[]`, `num[]` or `int[][]` operands by length and element
  order, stopping at the first difference. Nested arrays compare row by row.
  `!=` returns the inverse. An empty array literal can take its type from
  the other operand, and skipped rows in a grown grid compare as empty rows.
- Relational comparisons support matching `string` operands as well as the existing numeric operands. Strings compare lexically and case-sensitively by the sign of the bytewise `strcmp` result; this is not locale-aware or Unicode collation. A string may only be ordered against another string. This also applies to submitted string-task expressions and blocks.
- Boolean: `&&`, `||`, unary `!` (and aliases `and`, `or`, `not`). Logical operators and boolean negation require `bool` operands and return `bool`. `const` qualifiers are ignored. Known incompatible operands are rejected during type checking, including inside an expression arm that is not selected at runtime. Logical operators evaluate the left operand once, then evaluate the right operand only when needed: `&&` / `and` skip it when the left is false, and `||` / `or` skip it when the left is true. This also applies in global initializers and workers. Both operands are type checked even when the right operand is skipped at runtime. For example, `values.length() > 0 && values[0] > 0` safely guards an empty array.
- Assignment: `=`, with compound operators `+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, and `>>=`, plus postfix `++` / `--` shorthand for identifier assignments.
- Numeric self-addition through a local, parameter, or global identifier, using `+=` or the equivalent `value = value + rhs`, checks the right operand when its type is known. An `int` binding accepts `int`; a `num` binding accepts `int` or `num`, with an `int` right operand converted through normal fixed-point materialization. `const` qualifiers are ignored, unknown operand types keep their existing handling, and known incompatible types are rejected before LLVM is emitted. String `+=` keeps its existing `int` and `string` append behavior.
- Compound assignment also works on array element and record field targets such as `nums[i] += 1;`, `nums[i] >>= 1;`, and `point.x |= 1;`. The target base and index are evaluated once, and the selected element or field value is read before the right-hand side. Negative array indices select their element before right-hand-side effects, including changes to the array length. Explicit ordinary assignment such as `nums[f()] = nums[f()] + 1;` evaluates both written calls independently.
- Native array reads and `int[]`, `bool[]`, `string[]`, and declared-record array writes check the full signed 64-bit index before accessing a slot. Negative indices count from the end (`-1` selects the last item); an empty-array access or an index outside the array terminates the process with `abort`.
- Assigning a row through an `int[][]` or `string[][]` subscript grows the outer array when a non-negative index is at or beyond its current length, filling skipped slots with empty rows. A negative row index selects an existing row from the end. The row index must be less than `2147483647` so the resulting length fits the supported limit; a larger index or failed growth allocation terminates the process with `abort`.
- Conditional expression: `condition ? whenTrue : whenFalse`. The condition must be `bool` and is evaluated once; only the selected arm runs. Both arms are checked statically and must have matching underlying types. Native result types include `int`, `bool`, `num`, `string`, `bool[]`, `int[]`, `string[]`, `int[][]`, `string[][]`, `set<int>`, `set<string>`, maps, and records. Matching `num` arms keep the selected value and its scale. Matching `set<int>` and `set<string>` arms preserve the selected set; ordinary binding and return rules copy borrowed sets and release or transfer owned sets as appropriate. Nested conditionals keep their usual precedence. Submitted lambdas support conditional expressions with `int`, `bool`, `string`, `int[]`, `int[][]`, or `string[]` results; `num`, `bool[]`, and other array ranks remain unsupported there. Borrowed array or record results refer to the selected value; ordinary binding and return ownership rules still apply.
- Lambdas: single-parameter lambdas such as `int x -> x * 2`, block lambdas such as `int[] row -> { return row[0] < 0; }`, and multi-parameter comparator lambdas such as `(int a, int b) -> a - b`.
- UFCS (parser sugar): `value.method(args)` lowers to `method(value, args)` — parser-only sugar, no dynamic dispatch.
- Native `contains` builtins return `bool` for strings, searchable arrays and grids, maps, and sets. A matching declared `contains` function takes precedence when its parameter types exactly match the arguments; otherwise, native builtin dispatch applies. UFCS is parser sugar, so it follows the same rule. Direct calls and UFCS both support set membership, including `set<int>`, `set<string>`, and `set<Record>`. String set membership compares string contents. For example, an `int[]` with no matching user function uses native membership for both `contains(values, item)` and `values.contains(item)`.
- Native maps abort if allocation of the map header or a backing table fails during construction or growth. Linear maps abort before inserting a new key if the entry count would exceed 2,147,483,647. Hash-backed maps grow only when inserting a new key. Updating an existing key preserves capacity. An insertion aborts if the load threshold requires growing beyond 2147483647 slots.
- FIFO and priority queues accept `int` and declared records. Both check
  the element type on `push`. To queue a `bool`, a `string` or an array,
  wrap it in a record such as `record Job(int rank, string name)`.
- A FIFO `queue<T>` accepts `int`, `bool`, `num`, `string`, declared records, arrays and grids. Initialize it with `[]` or
  a list of items, such as `queue<int> pending = [1, 2]`. Use `push(item)`
  to enqueue and get the new length, `pop_left()` to remove and return the
  oldest item, and `length()` or `is_empty()` to query the queue. Popping
  from an empty queue aborts. Popping takes constant time, and pushing takes
  amortized constant time. Queue bindings share the same queue. Inserting a
  borrowed record copies it, and popping a record transfers ownership to the
  caller. A queued string remains valid if the original variable changes.
  Decimal items preserve their scale. Unpopped items are released when the
  last FIFO binding goes away. Direct `push(q, item)` and `pop_left(q)`
  also work.
  Queue types are supported for local variables, parameters, and function
  results.
- Native `set<int>` supports up to 2147483647 distinct values. Adding another distinct value at that limit aborts. Adding an existing value preserves the length. Construction and growth also abort if a required allocation fails.
- `set<int>.remove(item)`, `set<string>.remove(item)`, and `set<Record>.remove(item)` remove one matching value and return `true` when it was present, or `false` when it was absent. String sets compare string contents. Record values use the same structural field equality as `contains`; set record fields may be `int`, `bool`, or `string`. The remaining values keep their insertion order. For example, `pending.remove(node_id)` reports whether the node was still pending. A matching user-defined `remove` method takes precedence. Const sets cannot be mutated.
- Native `set<string>` values support `add(item) -> int`, `contains(item) -> bool`, `remove(item) -> bool`, `length() -> int`, `is_empty() -> bool`, `union(other)`, `intersection(other)`, and `difference(other)`. Membership, duplicate detection, removal, and set algebra compare string contents. Results keep insertion order and own independent string storage; `add` returns the set length, and adding a duplicate leaves its order unchanged. Borrowed strings are copied into the set, while owned strings transfer to it. Direct `contains(values, item)` and UFCS `values.contains(item)` both use the native set operation when no matching declared function takes precedence.
- Use `item in seen` and `item not in seen` with a `set<Record>` when the
  item has the set's declared record type. Membership compares the fields
  structurally, using the same equality as native record-set `contains`.
- Native `set<int[]>` supports literals, `add(item)`, `contains(item)`,
  `in`, `not in`, `length()`, and `is_empty()`. Array elements are compared
  by contents and order. The set copies arrays on insertion, so changing the
  original array leaves the stored key intact. `add` returns the number of
  distinct arrays in the set.
  - `rows.remove(item)` returns `true` if it removed an equal row. Remaining
    rows keep their order. Adding the removed row again places it last.
    Successful removal rebuilds the table and copies the remaining rows.
  - `rows.to_array()` and `to_array(rows)` return an independent `int[][]`
    snapshot in insertion order. Editing a snapshot row leaves the set unchanged.
  - `union`, `intersection` and `difference` take another `set<int[]>` and
    return an independent set. Union appends previously unseen rows from the
    second set. Intersection and difference keep matching and nonmatching
    rows respectively, in receiver order. For example, `[1, 2]` and `[2, 1]`
    are distinct rows in all three operations.
- `values.to_array()` and `to_array(values)` return an independent mutable array in insertion order, including for a const set. The result is `int[]` for `set<int>`, `string[]` for `set<string>`, `Record[]` for `set<Record>`, and `int[][]` for `set<int[]>`. Records and rows are copied so editing them leaves the set unchanged. For example, `string[] words = unique_words.to_array()` lets you sort the words without changing their order in the set.
- `print(values)` displays integer, string, and record sets in insertion order, enclosed in braces. Record elements print their field names and values.
- `set<Record>.union(other)` returns a new set containing the receiver's values followed by values from `other` that are not structurally equal to an earlier value. Both operands must have the same declared record type; record fields supported by set equality are `int`, `bool`, and `string`. The result owns cloned records, so adding or removing result values does not change either input. A const receiver is allowed, and a matching user-defined `union` method takes precedence.
- `set<int>`, `set<string>`, and `set<Record>` support `intersection(other)` and
  `difference(other)`. Intersection keeps receiver values also present in
  `other`; difference keeps receiver values absent from `other`. Both return a
  new set in receiver insertion order and leave the inputs unchanged, including
  for self-operations. String sets compare string contents. Record sets use
  structural equality for the existing supported `int`, `bool`, and `string`
  fields and own clones in the result.
  Matching operands must have the same set type, const receivers are allowed,
  and a matching user-defined UFCS method takes precedence.
- UFCS `length`, `is_empty`, `index_of`, and `hash` calls use their native result types when builtin dispatch applies; otherwise, a same-named user function supplies the result type. Primitive-array `index_of` keeps its existing user-function and record-constructor precedence. For example, `number.is_empty()` can call an `int`-returning `is_empty(number)` helper, while `values.is_empty()` remains the native boolean query. Native `length()`, `is_empty()`, and `hash()` query calls take no explicit arguments.
- Direct `length(value)` and `is_empty(value)` calls diagnose known unsupported receiver types before LLVM generation; exact matching user functions and record constructors keep their existing precedence and result types. A bare empty array argument is inferred from an exact matching user-function parameter, while calls without an exact match continue through native query validation.

### Thread pools and futures

- A zero-argument `pool.submit(() -> expression)` worker may capture one or more visible `string[]` bindings with any number of `string`, `int` or `bool` values, or one `bool[]` binding by itself. The captured values become read-only worker inputs and are copied synchronously during submission, so later mutation or scope exit does not change them. The worker may index the string-array snapshot, query it, iterate it, or pass it to a matching declared helper. A `bool[]` capture cannot be combined with other values.
- `thread_pool(n)` creates an explicit pool with exactly `n` worker threads. `n` must be from `1` to `2147483647`. If allocation, synchronization initialization, or worker creation fails during startup, any started workers are stopped and joined, initialized resources are released, and the process exits with `thread_pool startup failed`. A partially started pool is never returned. The runtime checks worker table and array snapshot sizes before allocation. If the thread runtime cannot allocate a submitted task, future, or supported task-argument snapshot, the process exits with `thread_pool submission failed` before a worker can access a missing allocation.
- `pool.submit(work)` or `pool.submit(work, value)` queues a top-level named function and returns `future<T>` immediately. When a value is supplied, its type must match the worker's single parameter type. Passing a `const` binding uses its underlying value type.
- Named workers may also use the exact signature `T fn(string, int[])`, with `T` equal to `int`, `bool`, or `string`, submitted as `pool.submit(work, text, values)`. Submission retains the string and copies the integer array synchronously; a named worker may mutate its private array copy. A zero-argument inline lambda may capture one visible `string` together with any number of visible `int` and `bool` bindings. Its string is retained, scalar values are copied into a private read-only worker environment, and later caller changes do not affect the task. It may also capture two or more visible strings when all captures are strings; these become a read-only `string[][]` snapshot. The combinations with string arrays are described below. Both forms use the existing future result handling, including repeatable awaits and worker exceptions. The separate `string[]` plus scalar capture form above follows the existing string-array task result rules. Mixed captures involving `bool[]` remain unsupported. Existing `int[]` plus scalar lambda captures are unchanged.
- Named workers may also use the exact signature `T fn(string[], int[])`, with `T` equal to `int`, `bool`, `string` or `string[]`, submitted as `pool.submit(work, lines, options)`. Submission copies both arrays synchronously, and the named worker may mutate its private copies.
- A zero-argument worker can capture multiple `string[]` bindings and mix
  them with `string`, `int` and `bool` bindings. For example,
  `pool.submit(() -> enabled ? prefix + words[i] : fallback)`
  snapshots all five bindings. A worker with an explicit
  `string[]` parameter can use the same mix, as in
  `pool.submit(string[] row -> prefix + row[i] + words[1], input)`.
  These workers may return `int`, `bool`, `string` or `string[]`.
- Submission copies each array and retains the strings before returning.
  The worker reads these snapshots even if the caller changes an element,
  reassigns a string, or leaves scope. Captured bindings are read-only.
  An explicit `string[]` argument is evaluated once before the captures.
- A submitted lambda can mix `int[][]`, `bool[][]` and `string[][]` grids
  with `int` and `bool` values. It can take an explicit argument of any of
  those five types. For example, `pool.submit(int i -> flags[i][0] ? names[i][0] : 'off', row)`
  evaluates `row` once before reading the captures.
- Workers combining different grid types may return `int`, `bool`, `string`
  or a one- or two-dimensional array of any of those types. For example,
  `pool.submit(() -> names[indexes[0][0]])` selects a string row using
  an integer grid and returns a `future<string[]>`. The future keeps the
  row alive after the worker finishes. Each `await()` copies the result,
  including every row of a returned grid.
- A named worker taking `(int[][], bool[][], string[][])` in that order
  supports the same results. For example,
  `pool.submit(check, numbers, flags, words)` snapshots all three grids
  before returning. Workers using only one grid type keep the result
  types supported for that input.
- Submission copies each grid independently, including empty and ragged
  rows. Even when two bindings refer to the same grid, a helper changing
  one private snapshot leaves the other unchanged. Repeated reads of one
  binding see the same snapshot. Named workers can take `(bool[][], int[])`
  or `(string[][], int[])` with the same result types as their single-grid
  counterparts. Both arguments are private snapshots.
- Workers returning `bool[][]` or `string[][]` can take no arguments,
  a grid matching the result type, or a matching grid followed by an
  `int[]`. A lambda can capture grids of the result type together with
  `int` and `bool` values. For example, `pool.submit(() -> flags)` returns
  a `future<bool[][]>` when `flags` is a boolean grid. Each `await()`
  copies the outer grid and every row, including empty rows. Editing a
  result leaves the submitted grid and later results unchanged.
- Named `int fn(bool[][])`, `bool fn(bool[][])`, `bool[] fn(bool[][])` and `bool[][] fn(bool[][])` workers are supported. Submission deep-copies the grid and every row, so later caller mutation or scope exit does not change the worker's input. Named `int fn(string[])` and `bool fn(string[])` workers retain their existing string snapshot behavior.
- Named `int fn(string[][])`, `bool fn(string[][])`, `string fn(string[][])`, `string[] fn(string[][])` and `string[][] fn(string[][])` workers receive a private deep snapshot of the outer grid and each row; the runtime retains each string until the worker finishes. The worker may mutate its private grid. Inline `string[][]` task parameters and zero-argument lambdas capturing visible `string[][]` bindings support `int`, `bool`, `string`, `string[]` and `string[][]` results when all grids contain strings; lambda inputs are read-only, may be combined with other grids and `int` and `bool` captures, and may be indexed, queried, or passed to matching `const string[][]` and `const string[]` helpers. Submission copies the grid synchronously, so caller mutation and scope exit do not change the worker input. Other result types and captures of other managed types remain unsupported.
- In a submitted lambda block, `for (const string[] row in batches)` iterates a direct `string[][]` binding. Each row is a loop-local copy. A nested loop can iterate its strings with a `string` or `const string` iterator. A declared helper call returning `string[][]` can supply the iterable. The helper runs once, and the owned grid is released when traversal ends or the worker exits.
- A named `num` worker may return `num` with `num fn()`, `num fn(num)`, `num fn(int)`, or `num fn(int[])`; a `const` parameter uses its underlying value type. An `int[]` argument is copied when submitted, so later caller mutation or scope exit does not change the worker input. These calls return `future<num>` and support `await()`, `is_done()`, and `wait_for()`. Other named `num` task signatures remain unsupported.
- Submitted lambdas may return `num` from fixed-point expressions or scalar blocks. An `int` or `int[]` task parameter may return `num`; a `num` task parameter must return `num`. An `int[]` task parameter is read-only and receives a submission-time snapshot, so caller mutation and scope exit do not change the worker input. Numeric literals, negation, arithmetic, comparisons, and declared helper calls follow the ordinary `int`/`num` rules. Blocks retain the existing scalar local and assignment rules and support initialized managed locals as described below; `num` locals and assignment to a `num` parameter are unsupported. A zero-argument lambda may return `num` with no captures, one captured `int` or `bool`, or multiple captured `int`/`bool` values. Multiple captures are packed into an `int[]` snapshot; booleans use 0 or 1, and later caller changes do not change the worker values. Strings and managed captures remain unsupported. A `num` result with an explicit task parameter cannot capture values. The existing future result scale and repeated `await()` behavior are used.
- In block workers, a lambda returning `num` may capture any number of `int` or `bool` bindings; captures of strings, arrays, and other types are unsupported.
- A local or global binding initialized or reassigned from a future-producing expression must match the exact `future<T>` type. This check applies when either the declared binding or produced value is a future, including const-qualified bindings; for example, assigning `future<bool>` to `future<int>` reports the binding name and both types.
- Submitted lambda blocks may declare initialized local `string`, `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]` bindings when an existing worker expression infers the exact declared type. A declaration is available after its initializer. Locals may be read, queried, passed to matching declared helpers, indexed, and iterated where the current worker rules allow it. Mutable `string`, `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]` locals may be reassigned from supported expressions of the same type, using the ordinary local copy and transfer rules; direct self-assignment is allowed. Constructors, records, maps, thread pools, futures, nested closures, and new initializer expression forms remain unsupported. Boolean-grid reassignment accepts only expressions whose type is already supported in a worker, such as an in-scope grid binding. The compiler releases owned managed local slots on normal worker return and when an exception escapes the worker; expression temporaries that were not stored in a slot remain outside this cleanup.
- `pool.submit(() -> expression)` accepts an inline zero-argument worker. Its body may use literals, calls to declared top-level helpers, and captured `int` or `bool` bindings visible from the enclosing function or uniquely declared top-level globals. It may also capture one `string` binding by itself. Grids or one or more `int[]` bindings may be combined with any number of `int` and `bool` captures. The nearest binding visible at the submission point is captured, including a parameter, a preceding local, or an enclosing loop or branch binding. A declaration enters scope after its initializer, and bindings in completed or sibling scopes do not hide an outer binding. A uniquely declared global remains available wherever no nearer local or parameter is visible. Captures are snapshotted when `submit` runs: strings retain their submitted value and arrays receive private deep copies, so later caller reassignment or mutation does not change the worker's view. Each captured array binding gets an independent snapshot, even when distinct bindings refer to the same caller array; repeated references to one binding share its worker-private array. Captured bindings are read-only, though a declared helper may mutate an array snapshot passed to it. A captured `int[]` may be indexed, passed to a matching declared helper, queried with `length()` or `is_empty()`, and iterated directly in a block. Captured strings and nested integer arrays support the same queries and matching helper calls; captured boolean and string grids may be indexed, queried, and passed to matching const helpers. Any number of scalar captures may produce direct `int` or `bool` results. A submitted lambda may also return an in-scope `string`, `int[]`, `int[][]`, or `string[]` identifier, or a matching declared helper call that produces one of those types, including nested helper calls and existing queries or indexing over helper results. For example, a helper returning `string[]` may supply an argument to another helper inside a submitted lambda, and a helper-produced `string[]` may be indexed to a `string`. An `int[]` helper result may be indexed to an `int`. Direct indexing of an owned `int[][]` result from a helper call is also supported when that temporary has only that row-index use in the same block: the selected row is copied before the outer array is released. Named and borrowed nested arrays continue to yield borrowed rows. Across submitted blocks, foreach accepts a direct `int[]` task parameter or capture, direct `bool[]` or `string[]` task parameters, and a direct `int[][]` task parameter with a `const int[]` row iterator. Nested scalar iteration over each row is supported. Each `const int[]` row iterator is a loop-local copy. Indexed scalar reads from an in-scope `int[][]` parameter or capture remain supported. These results use the existing future result handling, so returned strings remain valid and each await of an array result yields an independent mutable snapshot. A block form `pool.submit(() -> { ... })` supports scalar locals, scalar-local assignments, the managed local declarations described above, control flow, and returns. The lambda takes no task argument. Lambda results may be `future<int>`, `future<bool>`, `future<num>`, `future<string>`, `future<int[]>`, `future<bool[]>`, `future<int[][]>`, `future<bool[][]>`, `future<string[][]>`, or `future<string[]>` when all return expressions have the same exact type and each path returns or throws. Other managed capture combinations, arbitrary direct global access, builtin-only calls, other method calls, constructors, function values, and nested closures remain unsupported.
- `pool.submit(int x -> expression, value)` and `pool.submit(bool flag -> expression, value)` accept a single-parameter inline scalar worker. The supplied value must match the parameter type; const `int` and `bool` values are accepted. The body may also read grids and captured `int` and `bool` bindings visible from the enclosing function or uniquely declared globals, using the nearest binding at the submission point. The task argument is evaluated once before capture values are read, and captures are copied when `submit` runs. The explicit parameter may be assigned inside a block; captured values are read-only. The parameter shadows an enclosing binding with the same name. The body may return `int`, `bool`, `string`, `int[]`, `int[][]`, or `string[]`, using the parameter, captures, literals, and calls to declared top-level helpers. Matching conditional expressions may also return `string`, `int[]`, `int[][]`, or `string[]` values. Helper calls support exact arity and argument checking, nested and forward calls, and cached functions; helper parameters may be `int`, `bool`, `string`, `int[]`, `int[][]`, or `string[]`. Managed helper results may be passed to matching helpers, queried with existing `length()` or `is_empty()` calls, or indexed using the existing array rules. An `int[]` helper result can be indexed to an `int`. Direct indexing of an owned `int[][]` result from a helper call is also supported when that temporary has only that row-index use in the same block: the selected row is copied before the outer array is released. Named and borrowed nested arrays, including indexed rows from an in-scope `int[][]` parameter or capture, continue to yield borrowed rows. Across submitted blocks, foreach accepts a direct `int[]` task parameter or capture, direct `bool[]` or `string[]` task parameters, and a direct `int[][]` task parameter with a `const int[]` row iterator. Nested scalar iteration over each row is supported. Each `const int[]` row iterator is a loop-local copy. Integer arithmetic, bitwise and shift operators require `int` operands; ordered comparisons accept two `int` operands or two `string` operands, with mixed pairs rejected; equality requires matching `int`, `bool`, or `string` operands. Boolean negation and logical operators require `bool` operands. The expression determines the result type, so `int x -> x > 0` returns `bool`. Builtin-only calls, other method calls, constructors, function values, and nested closures remain unsupported.
- A worker returning `bool[]` can take no arguments, a `bool[]`, a
  `bool[][]`, or a `bool[][]` followed by an `int[]`. For example,
  `future<bool[]> selected = pool.submit(bool[][] rows -> rows[i], grid)`
  uses the grid and index from submission time. The future keeps the
  selected row alive. Each `await()` returns a new mutable array, so
  changes to one result leave the original grid and later results intact.
- `pool.submit(bool[] flags -> expression, value)` accepts an explicit boolean-array task parameter with an `int`, `bool` or `bool[]` result. The task argument must have type `bool[]`; the worker receives the existing private snapshot made at submission, so later caller mutation does not affect it. The read-only parameter can be indexed, queried with `length()` or `is_empty()`, or passed to a declared helper that accepts `bool[]`. Expression and scalar block bodies are supported. Additional captures are unsupported with this parameter. Fixture 269 covers a `length()` expression; fixture 595 covers helper calls, indexing, block control flow, empty arrays, mutation after submit, and repeated awaits; fixture 596 preserves the capture rejection. A scalar block may also iterate this direct task parameter with `for (bool flag : flags)` or a `const bool` iterator; other bool-array expressions remain unsupported (fixtures 630/631).
- `pool.submit(bool[][] grid -> expression, value)` accepts an explicit boolean-grid task parameter with an `int`, `bool`, `bool[]` or `bool[][]` result. Submission deep-copies the grid and every row, so later caller mutation does not affect the worker. The read-only parameter can be indexed, queried, or passed to a matching declared helper. A block worker may iterate the grid with a `const bool[]` row iterator and then iterate each row with a `bool` or `const bool` iterator. The worker can also capture other grids and `int` and `bool` bindings. Fixture 781 covers a boolean result; fixture 788 covers row iteration, ragged and empty rows, and snapshot isolation; fixture 789 covers an integer capture and fixtures 790–792 preserve the read-only, result-type, and const-row boundaries.
- A submitted lambda may take a `string`, `int[]`, or `int[][]` task parameter and return `int`, `bool`, or a managed value produced by a matching declared helper, using either an expression or the scalar block form described below. String-valued workers may use the existing no-argument, `int`, `bool`, `string`, `int[]`, `int[][]`, and `string[]` task signatures. Named workers and lambdas may return strings from `int[]`, `int[][]`, or `string[]` task arguments. A zero-argument lambda may capture the combinations described above; an explicit scalar task parameter may combine with scalar captures in an `int[]` environment, and an explicit `int[]` task parameter may combine with scalar captures and additional `int[]` captures in an `int[][]` environment. A worker with an explicit `int[][]` task parameter may capture other grids and `int` and `bool` bindings. For example, `pool.submit(int[][] rows -> rows[i][0] + offset, grid)` evaluates the grid argument once before reading the captures. Submission snapshots every row and both scalars, preserving empty and ragged grids. Explicit `string` task parameters cannot capture additional bindings. Array task parameters or extra captures may also concatenate strings inside `int` or `bool` results. A worker may pass through its managed parameter as a result, and an `int[][]` parameter may return an indexed `int[]` row. All block return expressions must have the same exact type and every path must return or throw. The parameter may be passed whole to a declared top-level helper whose matching parameter has the same managed type; helpers may also take scalar arguments and return `int`, `bool`, `string`, `int[]`, or `int[][]`. Managed helper results can be passed to further helpers and queried with `length()` or `is_empty()`. An `int[]` helper result may be indexed to an `int`. Direct indexing of an owned `int[][]` result from a helper call is also supported when that temporary has only that row-index use in the same block: the selected row is copied before the outer array is released. Named and borrowed nested arrays, including an in-scope `int[][]` parameter, continue to yield borrowed rows. Across submitted blocks, foreach accepts a direct `int[]` task parameter or capture, direct `bool[]` or `string[]` task parameters, and a direct `int[][]` task parameter with a `const int[]` row iterator. Nested scalar iteration over each row is supported. Each `const int[]` row iterator is a loop-local copy. Managed lambda parameters are read-only in the worker. Const caller bindings and const helper parameters are accepted. Strings remain valid for the task, and submitted arrays are private snapshots; a helper may mutate its array parameter without changing the caller's array. An `int[]` task parameter may also capture read-only `int` or `bool` bindings and one or more `int[]` bindings from the enclosing function or eligible globals. The task argument is evaluated once before capture values are read; the task array and each captured array binding are snapshotted when `submit` runs, so later caller changes do not affect the worker. Distinct bindings receive independent snapshots even when they refer to the same source array; repeated references to one binding share its worker snapshot. Array task and capture bindings are read-only in the worker, though a declared helper may mutate a private snapshot passed to it. Captured arrays may be indexed, passed to matching helpers, queried with `length()` or `is_empty()`, and iterated directly in a block. Other managed captures, direct mutation, and nested closures remain unsupported for lambdas with an explicit task parameter; string-array indexing is supported for an explicit `string[]` parameter, as described below. A worker may directly index `int[]` to read an `int`, or `int[][]` to read a borrowed `int[]` row and then an `int`; index expressions must have type `int` and are evaluated once. It may call zero-argument `length()` and `is_empty()` on a string, an `int[]`, an `int[][]`, or a borrowed row from a nested array. These reads can appear in expression and scalar block workers, and borrowed rows can be passed to matching declared helpers. Fixtures 311 and 312 cover managed parameter reads and helpers; fixture 314 covers scalar captures, array and capture snapshots, scope exit, helper mutation, and repeated success and error awaits.
- An explicit `string[]` task parameter in a submitted lambda may return `int` or `bool` through the supported scalar expression and block forms, return `string` from a string expression, indexed element, or matching declared helper, or return `string[]` from its `string[]` parameter or a matching declared helper. It supports `length()`, `is_empty()`, indexing, and matching declared helper calls. The read-only parameter is copied when `submit` runs, and its elements remain valid until the worker finishes. Workers with additional string, string-array or scalar captures may also return `string[]`. Fixtures 600 and 907 cover named and lambda workers, source mutation and scope exit, empty arrays, repeated awaits, and task exceptions.
- A worker can return a string array from a helper or select a row with
  `future<string[]> selected = pool.submit(string[][] rows -> rows[i], grid)`.
  The worker reads the grid and index as they were at submission. The
  future keeps the result alive after the worker finishes, and each
  `await()` returns an independent array. Editing one result leaves the
  caller's grid and later results unchanged.
- Submitted lambda expressions and scalar blocks may use string literals, compare matching strings with `==`, `!=`, `<`, `<=`, `>`, or `>=`, and index a scalar `string` with an `int` index. String ordering uses the same case-sensitive bytewise ordering as ordinary expressions. These expressions can form `bool` predicates or return a `string` through the existing `future<string>` path. Matching string, `int[]`, and `int[][]` conditional results are also supported when each arm is a valid worker expression, including declared helper calls. Nonempty `int[]` literals with `int` elements and nonempty `int[][]` literals with `int[]` elements are supported in submitted expressions and returns; rows may be nonempty literals, helper results (including a typed empty-row helper), typed `int[]` identifiers, or indexed rows. A bare empty outer or row literal has no inferred type. Mixed scalar/row elements, `bool[]`, string arrays, and three-dimensional literals remain unsupported. Negative string indices count from the end; out-of-range and empty-string indices yield an empty string, matching ordinary string indexing. Submitted workers support `+` between two strings or between a string and an integer in either order; at least one operand must be a string, while integer plus integer remains arithmetic. String-array indexing is supported for a `string[]` task parameter; string-array literals remain unsupported. Managed local declarations and reassignment follow the rules described above.
- A submitted scalar lambda block may declare initialized `int`, `bool`, `const int`, and `const bool` locals, assign to mutable scalar locals or its parameter (including compound assignment), and use in-scope locals in expressions, helper arguments, conditions, and returns. Initializers and assignment values follow the same exact scalar rules as expression lambdas. A lambda may read captured `int` or `bool` bindings; they are read-only inside the worker. A zero-argument lambda may capture one managed `string` by itself, or combine scalar captures with grids or one or more `int[]` bindings. Managed captures are read-only and snapshotted at submission. Captures are copied at submission, and assignment to a captured name is rejected. Any number of scalar captures may produce direct `int` or `bool` results. Managed helper results extend the supported result types as described above. Captured `int[]` bindings may be used as direct foreach iterables. A local enters scope after its initializer; locals declared in a branch or loop remain private to that body. Every local name must be unique across the whole lambda, including its parameter or captured bindings and declarations in nested or sibling branches and loops. `while` loops accept bool conditions and may nest. C-style `for` loops require an initialized scalar declaration or assignment, a `bool` condition, and a scalar assignment update; an omitted condition means `true`. The initializer's local is visible only inside the loop. Updates are checked before the body, so body locals cannot be referenced there. `break` and `continue` target the nearest enclosing `while` or `for`, including when used inside an `if` branch; `continue` runs a `for` update and `break` skips it. A block may throw a supported string expression, for example `if (value < 0) { throw 'negative: ' + value; }`. A throw terminates that path, but at least one value return is required to infer the future result type. Conditions remain `bool` expressions under the existing scalar condition rules; returned expressions follow the lambda result rules above. Every reachable path must return or throw. The compiler does not count loops as guaranteeing termination, even when their condition is `true`, so a fallback return or throw after a loop is required. Every return expression, including unreachable returns and returns inside loops, must have the same exact type. For example, `pool.submit(int value -> { int doubled = twice(value); doubled += 1; const int result = doubled; if (result > 0) { return result; } else { return 0; } }, input)` returns `future<int>`. Managed results may also come from matching declared helper calls, including nested calls and existing queries. An `int[]` helper result may be indexed to an `int`. Direct indexing of an owned `int[][]` result from a helper call is also supported when that temporary has only that row-index use in the same block: the selected row is copied before the outer array is released. Named and borrowed nested arrays continue to yield borrowed rows. Across submitted blocks, foreach accepts a direct `int[]` task parameter or capture, direct `bool[]` or `string[]` task parameters, and a direct `int[][]` task parameter with a `const int[]` row iterator. Nested scalar iteration over each row is supported. Each `const int[]` row iterator is a loop-local copy. Direct declared `int[]`, `bool[]`, `string[]`, `int[][]`, and `bool[][]` helper calls are supported as foreach iterables; helper-produced grids require a `const int[]` or `const bool[]` row iterator matching the grid, and owned helper results remain alive through the loop. Other helper-produced arrays and selected `int[][]` rows remain unsupported. Nonempty `int[]` literals with `int` elements and nonempty `int[][]` literals with `int[]` elements are accepted as worker expressions and return values. Bare empty outer and row literals have no inferred type; mixed scalar/row elements, `bool[]`, string arrays, and three-dimensional literals remain unsupported. Other constructed values remain unsupported. Helper calls use ordinary function behavior: helper bodies may have side effects, read globals, or throw, and task exceptions are rethrown by `await()`. Callers remain responsible for safe access to mutable globals across worker threads. Access to any additional global, builtin-only calls, other method calls, constructors, function values, nested closures, and other unsupported statements remain unsupported.
- Submitted scalar blocks also support `switch` with an `int` subject, `int` case expressions, and at most one optional `default`. The subject and case expressions use the current outer scalar scope and declared scalar helpers. Case and default bodies have private local scopes, while local names remain unique across the whole lambda. Case expressions are evaluated in source order until the first match; only the matching body runs, with no fallthrough. A switch does not create a break target: `break` and `continue` inside it keep targeting the nearest enclosing `while` or `for`. Switch branches do not guarantee termination, even with a default, so a fallback return or throw after the switch is required. At least one value return is needed to infer the future result type. Return expressions in every branch, including unreachable branches, must have the same exact type.
- Submitted scalar blocks support `for (int i : range(end))`, `for (int i : range(start, end))`, and `for (int i : range(start, end, step))` with int bounds from in-scope scalar values and declared scalar helpers. Bounds are evaluated once, from left to right, before the loop; the end is exclusive. One- and two-bound ranges use ascending unit steps. Three-bound ranges accept positive or negative steps; a direction mismatch produces no iterations, and a zero step fails as for ordinary stepped ranges. Each iteration initializes a fresh iterator from the current counter, so assigning to the iterator does not change progression. The iterator is scoped to the loop body, and its name remains unique across the whole lambda. These loops use scalar bounds directly and do not allocate the array produced by an ordinary `range(...)` call. A direct `int[]`, `bool[]`, or `string[]` task parameter may be iterated with a matching `int`, `bool`, or `string` iterator, respectively; direct declared helper calls returning `int[]`, `bool[]`, or `string[]` may also be iterated with a matching scalar iterator, helpers returning `int[][]` or `bool[][]` may be iterated with a `const int[]` or `const bool[]` row iterator, respectively. `const` iterators are supported for both forms. Array loops evaluate the iterable once and use ordinary array iteration: the current length is checked each iteration and the current element is read, so mutations made by helper calls can affect later iterations. Task-array bindings remain private submission snapshots. Owned helper results remain alive through the loop and are released on normal completion, `break`, early `return`, or an escaping throw. A string iterator is a loop-local binding, so assigning to it does not replace an element in the task array. Neither range nor array loops guarantee a return, so a fallback return or throw is required after them.
- Submitted scalar worker foreach loops also accept direct declared helper calls returning `set<int>` or `set<string>`, with matching `int` or `string` iterators; const iterators are also accepted. The helper runs once; the owned set remains alive through the loop and is released on normal completion, `break`, early return, or an escaping throw. Workers may store a set helper result in a local binding for iteration. Sets cannot be task arguments or captures.
- Const pool bindings support `submit`; const future bindings support `await`, `is_done`, and `wait_for`. Const still prevents reassignment.
- Assigning a borrowed named `thread_pool` or `future<T>` handle to a local binding retains it, so both bindings remain usable. Fresh pool and submitted-future results transfer into the binding. This applies to mutable and const aliases and all supported futures: `future<int>`, `future<bool>`, `future<num>`, `future<string>`, `future<int[]>`, `future<bool[]>`, `future<int[][]>`, `future<bool[][]>`, `future<string[][]>`, and `future<string[]>`.
- A global future binding owns one reference. Assigning a borrowed future
  retains it before releasing the previous handle, so aliases and
  self-assignment remain valid. A fresh submission transfers its reference.
  Finish all concurrent reads of the binding before reassigning it.
- Submitted functions may return `int`, `bool`, `string`, `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]` or `string[][]`; they may accept zero arguments or one `int`, `bool`, `string`, `int[]`, `bool[]`, `int[][]`, or `string[][]` argument. A worker returning `string[]` can take no arguments, a `string[]` or a `string[][]`. Either array input can be followed by an `int[]` argument. A `string[]` task argument also supports `int`, `bool`, and `string` results; other result types keep their existing signatures. A `bool[]` task argument supports `int`, `bool` and `bool[]` results. A `string[][]` task argument supports `int`, `bool`, `string`, `string[]` and `string[][]` results.
- `future.await()` blocks until completion and returns the task result. A task exception is rethrown by `await()` on the calling thread. The future preserves its message independently of submitted argument bindings; repeated or concurrent awaits each give the caller an owned reference to the message. A caught message remains valid after the final future handle is released.
- `future.is_done()` returns whether the task has completed without blocking.
- `future.wait_for(milliseconds)` waits for the requested timeout using the system wall clock and returns whether the task completed; clock adjustments can affect the elapsed duration. It does not consume the result; call `await()` afterward. Nonpositive durations only check the current completion state. Avoid pool dependency deadlocks: tasks must not all block waiting for work queued to the same fixed-size pool.
- String task arguments and results share immutable managed values across workers; repeated awaits preserve the result. Literals and borrowed string parameters forwarded through helpers are copied into a managed value before submission retains them. Some managed bindings may also be copied at this boundary; owned string temporaries keep their existing path. Internal string reference counts, character caching, runtime counters, and native memoization tables for `cached` functions are synchronized. The scoped audit and concurrency/lifetime checks cover these runtime paths on macOS arm64; they do not establish safety for arbitrary user code or foreign libraries. User globals and mutable containers, including accesses made inside cached function bodies, are not synchronized.
- For the worker signatures above, arrays and grids of `int`, `bool` and
  `string` cross the queue as snapshots. Submission copies the outer grid and
  each row before queuing the task. Later caller mutations cannot change the
  worker input. The runtime releases array arguments after success or failure.
  When a `string[]` worker returns its input, the future takes ownership of that
  snapshot. Each `await()` returns a fresh copy of the array or grid result.
  Records, maps, sets, queues, files, pools, futures and closures cannot be
  passed as task arguments or returned as task results.
- Multiple workers may await the same initialized, read-only future binding.
  Keep the binding alive and unchanged until all readers finish. For
  array and grid results, the future keeps its completed result
  alive while each reader copies it. These copies can run concurrently.
  Mutating a returned array or grid row does not affect other readers or
  later awaits. Use a separate producer pool if waiting would occupy every
  worker needed to complete the task.
- Releasing the last pool handle drains queued work and joins the workers
  before returning. Leaving a scope provides this guarantee only if no
  other pool handle remains. A retained future can still be awaited after
  the pool shuts down. Wait for tasks in other pools separately.

```tb
int worker_id():
    return 7

int main(string[] args):
    thread_pool pool = thread_pool(2)
    future<int> id = pool.submit(worker_id)
    print(id.await())
    return 0
```

#### Iterating collections in submitted blocks

A worker can iterate a nonempty, homogeneous literal of type `int[]`,
`bool[]`, `string[]`, any corresponding two-dimensional grid, `set<int>`
or `set<string>`. Use a matching scalar iterator or a const row iterator
for a grid. Empty untyped literals and mixed element types are rejected.
These literal rules apply to worker loops only.

```tb
future<int> task = pool.submit(() -> {
    set<int> numbers = {2, 2, 3}
    int total = 0
    for (int n : numbers) {
        total += n
    }
    for (string word : [['one'], ['two']][0]) {
        total += word.length()
    }
    return total
})
```

The example returns 8. Local sets can be initialized from matching
nonempty literals, set helpers or other local sets. A loop borrows a
named collection. A direct literal or helper result is evaluated once
and released when the loop exits, including on break, return or throw.

For `grid[i]`, the worker evaluates the grid and integer index once,
in that order, then copies the selected row for the loop. Later changes
to the source leave the iteration unchanged. A helper or literal grid
is held in a managed local until replacement or worker cleanup.

#### Calling void helpers in submitted lambdas

A submitted block can call a declared `void` helper as a statement. For
example, given `void check(int value)`, a worker can validate its input
before computing a result.

```tb
future<int> task = pool.submit(int value -> {
    check(value)
    return value * 2
}, 7)
```

Use direct calls with the same argument types and count as the helper
declaration. A standalone call cannot discard a value. If an argument or
the helper throws, the nearest worker handler can catch the error.
Otherwise, `await()` raises it. Temporary arguments are released on either
path.

#### Exceptions in submitted lambdas

A submitted block can throw a string literal, a string binding, a computed
message, or the string result of a declared helper. A catch binding declared
as `exception` or `string` is a read-only string visible only inside that
handler. You can inspect it, return it, rethrow it with `throw message`, or
add context before throwing again.

```tb
future<int> checked = pool.submit(int value -> {
    try {
        if (value < 0) {
            throw 'negative: ' + value
        }
        return value
    } catch (exception message) {
        throw 'input error: ' + message
    }
}, -3)
```

Each `checked.await()` raises `input error: negative: -3`. Both branches
start from the same outer scope and may update mutable scalar locals
declared there. Branch-local declarations stay private, and names must be
unique across the lambda. A `try` guarantees termination only when both
branches return or throw. At least one value return is required to infer
the future type, and all returns must agree, including unreachable ones.
Loop control inside either branch follows the enclosing loop. Scalar range
loops still use scalar bounds without allocating an array.

#### Global reads and nested lambdas

Where a global name appears determines when a worker reads it.

- **Inside a submitted lambda**, a supported global binding used by name
  is captured when `submit` runs. The nearest local or parameter takes
  precedence. Keep the source stable while the caller takes the snapshot.
  After `submit` returns the caller may change the captured value or leave scope. The task
  keeps its own inputs through return or exception. Captured bindings are
  read-only in the lambda.
- **Inside a named worker or a helper it calls**, a global read accesses
  the shared binding when that code runs. This also applies to a helper
  called from a submitted lambda. Capturing a global in the outer expression
  does not redirect reads inside the helper to the snapshot. Pass a value
  as a helper argument when it should come from the snapshot.

```tb
int limit = 3

int read_limit():
    return limit

int main():
    thread_pool pool = thread_pool(2)
    future<int> copy = pool.submit(() -> limit)
    limit = 5
    future<int> shared = pool.submit(() -> read_limit())
    print(copy.await())    # 3
    print(shared.await())  # 5
    limit = 7
    return 0
```

Initialize shared state before submitting readers. Submitting from `main`
lets all global initializers finish first. The pool synchronizes task
delivery and future completion. It does not lock globals, their contents,
or resources reached through aliases. Keep shared values alive and
unchanged until all readers finish. Await every reader, including tasks in
other pools, before replacing a binding, updating a row, or closing a
resource. If a reader throws, handle that exception and still wait for
the others. Neither a timeout nor dropping a future establishes completion.

A submitted lambda cannot contain another lambda, including an array
callback or another inline submission. No reference to a worker local can
escape through a nested closure. For synchronous work, put the callback
in a named helper and pass the inputs explicitly. For example,
`pool.submit(() -> adjusted_total(weights, offset))` can call this helper.

```tb
int adjusted_total(int[] values, int extra):
    return values.map(int value -> value + extra).sum()
```

A separate task submitted by a named helper has its own input snapshots
and future. The outer task can finish while that separate task is
still running. A helper that starts another task must arrange for any shared
resources to remain valid until that task finishes too. Avoid waiting on
a pool whose workers are all blocked on tasks queued to it.

7. Statements and control flow

- Expression statement: `expr;`.
- Variable declaration statement: `int i = 0;`.
- Blocks support two forms:
  - braces: `if (cond) { ... }`
  - indentation with a mandatory colon: `if (cond): ...`
- In indented blocks, statements may end at newline instead of `;`.
- If/else: `if (cond) { ... } else { ... }` or `if (cond): ... else: ...`.
- While loops: `while (cond) { ... }` or `while (cond): ...`.
- For loops (C-style): `for (int i = 0; i < n; i++) { ... }` or `for (int i = 0; i < n; i++): ...` — lowers to structured IR with condition, body, update and end labels.
- Foreach (array or set iteration): `for (string line : lines) { ... }`, `for (string line : lines): ...`, `for (string line in lines) { ... }`, or `for (string line in lines): ...`. Arrays of declared records can also be iterated; record fields are available through the loop binding.
- Ordinary foreach loops can infer the element type. Use `for (const item : items)`
  for a read-only binding or `for (var item : items)` for a mutable one.
  A bare name such as `for (item in items)` is also mutable. Both `in`
  and `:` work with inferred and explicit types. Use a typed source when
  iterating an empty array, since `[]` alone has no element type.
- Use a flat `const` or `var` pattern to unpack each tuple, record or array
  row before running the body. The same length checks apply as in local
  declarations. Names are scoped to the loop body. Iterating a map directly
  yields keys. Use `entries()` for key/value pairs.

  ```tb
  map<string, int> counts = {'red': 3, 'blue': 4}
  for (const (key, value) : counts.entries()):
      print(key + ' ' + value.to_string())

  int[][] rows = [[1, 2], [3, 4]]
  for (var (left, right) in rows):
      left += right
      print(left)
  ```

- Arrays and strings support `enumerate()` and `zip(other)`. Enumeration pairs each zero-based index with its value. Zip pairs values at the same index and stops when either input ends. Strings use ordinary string indexing. Give empty arrays an element type.
- Direct foreach loops evaluate the inputs once, left to right, without building an array of pairs. Unpack each pair or bind it to a single name and use `.item1` and `.item2`. Outside a direct loop, both methods return a reusable array of tuples.

  ```tb
  string[] words = ['red', 'blue']
  for (const (i, word) : words.enumerate()):
      print((i, word))
  for (const (word, size) : words.zip([3, 4, 5])):
      print(word.length() == size)
  (int, string)[] indexed = words.enumerate()
  ```

- A foreach loop evaluates its iterable once and checks the current length on each iteration. Borrowed arrays keep their existing alias behavior. Owned `int[]` helper-call and literal results, plus a selected row copied from an owned `int[][]` helper result, stay alive through the loop and are released at normal completion or `break`; `continue` keeps the iterable for the next iteration, and an early function return releases it with the other owned locals.
- An ordinary foreach over an owned `set<int>` or `set<string>` source keeps the set alive through traversal and releases it on normal completion, `break`, early return, or an escaping throw.
- `for (string key in counts)` iterates the keys of a native `map<string, V>` for any supported value type `V`. The iterable is evaluated once and its keys are copied in `counts.keys()` order before the loop. Keys inserted inside the loop are only visible to a later traversal.
- `for (int key in counts)` iterates a native `map<int, V>` using an independent snapshot in `counts.int_keys()` order. Each iteration yields an integer key. Keys inserted during the loop are visible on the next traversal.
- `for (const int[] key in cells)` iterates the keys of a native `map<int[], V>`. The loop uses one independent `int[][]` snapshot in `cells.keys()` order.
- A foreach iterator may be declared const with an explicit type, for example `for (const string line : lines) { ... }` or `for (const int value in values): ...`. The binding is read-only in the loop body; the source container and other aliases keep their existing mutability. Const iterators are also supported for range loops inside submitted scalar workers.
- Prefix a loop with a label, such as `candidate: for (int i = 0; i < n; i++):` or `scan: while searching:`. The label can also appear on its own line at the same indentation. Inside that loop, `continue candidate` advances the named loop and runs its update, if any. `break candidate` exits it. An unlabeled jump targets the innermost loop. Labels are visible inside their loop bodies, and nested labels must have distinct names.
- An ordinary direct `for (int i : range(n))`, `for (int i : range(start, end))`, or `for (int i : range(start, end, step))` can iterate without constructing an array. Bounds are evaluated once from left to right; assigning to the iterator does not change the loop's progression. The existing range length limit and stepped-range zero-step check still apply. Non-direct uses of `range(...)` produce the usual independent array.
- Values changed in a runtime loop use their current iteration values, including in reads that appear before the write in the loop body. Unmodified constants remain eligible for compile-time folding.
- Switch: `switch (expr) { case value: { ... } default: { ... } }` or:

  ```tb
  switch (expr):
      case value:
          ...
      default:
          ...
  ```

  Switch has no fallthrough and supports `int`, `string`, and enum values.
- Continue and break are supported inside loop bodies, including nested `if` / `switch` blocks within `for`, `foreach`, and `while`.
- A `continue` in a C-style `for` loop runs its update before testing the condition again; `break` and `return` skip the update.
- `return;` is allowed inside `void` functions for early exit.
- Reaching the end of a `void` function releases its managed local values just like an explicit `return;`. Borrowed parameters remain available to the caller.
- Empty brace bodies such as `void noop(string text) {}` are allowed. Calls still evaluate their arguments, and borrowed values remain available to the caller. An empty `int main` returns `0`; other non-void functions must return a value or throw on every reachable path.
- Reaching the end of an `int main` without an explicit return releases its managed local values before the generated entry point returns `0`, including local thread pools that must stop and join their workers. Borrowed parameters and globals remain outside that local cleanup.
- No extra trailing return is needed when every reachable path in a non-void function returns or throws.
- Returning a local map transfers its owned value to the caller, which keeps it alive until that value is released. Mutable and const local maps follow this rule. Returning a borrowed parameter or global map produces an independent copy.
- Returning a function-local `int[]`, `bool[]`, `int[][]`, or `string[]` transfers that owned array to the caller, which releases it normally. Const local arrays follow the same rule. Returning a borrowed parameter or global array produces an independent copy. Returning a borrowed `bool[]` field of a record parameter also produces an independent copy.
- Returning a string from a function preserves the value before releasing that function's local variables. This includes direct local bindings and strings read from a local array or record field; borrowed parameters and literals keep their existing behavior.
- Managed string parameters begin as borrowed values. If a parameter is replaced, the function owns and releases the replacement on normal return, early return, void fallthrough, or exception unwind; the caller's original value remains owned by the caller. Returning or throwing a parameter prepares a separate value before releasing the function's replacement. This also applies to enum and `exception` parameters after their existing string normalization. When an exception escapes a function, its owned managed parameter and local slots are released before the same owned message is propagated to the previous handler. This includes managed locals of arrays, records, maps, sets, thread pools, and futures. `exception` values stored in an exception global use the existing string-copy/retain behavior, and globals keep their existing process lifetime. Cleanup covers values held in parameter and local slots; owned expression temporaries that were not stored in a slot may still need separate cleanup support.
- Exceptions use `throw expr`, where `expr` must be string-compatible. `exception` is currently a string-backed alias for catch bindings.
- Catch exceptions with `try` / `catch`, using either indented or brace-delimited bodies:

  ```tb
  try:
      throw 'boom'
  catch (exception err):
      print(err)
  ```

  ```tb
  try { throw 'boom'; } catch (string err) { print(err); }
  ```

  A direct throw caught in the same function preserves preceding local mutations
  and live arrays, strings, and other function-owned values. The catch receives
  a string snapshot that remains valid if the original message binding changes.
  Nested throws use the nearest active try; a throw from a catch uses an enclosing
  try, if present. Catch messages own their string snapshot, including messages
  thrown by another function or worker, and may be returned or rethrown safely.
  Functions with owned managed bindings release those slots when an exception
  escapes, then restore the prior handler and propagate the message. A catch in
  the same function keeps its bindings alive until ordinary scope cleanup.

  If an exception is not caught, the program prints its message and exits with a non-zero status. Missing `read_file` and `read_lines` inputs and failed `list_dir` operations print `<helper>: <path>` and exit with status 1 when uncaught. Functions with managed parameter or local slots release their owned bindings as the exception propagates. Owned expression temporaries that are not in slots and foreign or C-side resources skipped by `longjmp` are outside that cleanup, so this is not general exception-unwind safety.

8. Arrays and slices

- Array literal: `['a', 'b', 'c']`.
- Declared records support two-dimensional arrays. For example, with
  `record Pos(int r, int c)`, a queue of configurations can use
  `Pos[][] pending = [[Pos(1, 2)], []]`. Read a field with
  `pending[0][0].r`. The outer `length()` counts rows, including empty ones.
  Array literals, row assignment, and `pending.push(row)` copy borrowed rows
  and take ownership of temporary rows. `Pos[] first = pending.remove_at(0)`
  transfers the removed row to the caller. It remains valid after clearing
  the grid. Indexing borrows a row. Use `pending[0].copy()` for an independent
  snapshot. Arrays of records support up to two dimensions.
- Local and module-level `bool[][]` variables can be initialized with nested boolean-array literals, for example `bool[][] grid = [[true, false], [], [false]];`. Empty outer grids and empty rows use the declared type context. Borrowed rows are snapshotted independently; owned row literals transfer into the new grid. Globals keep their process-lifetime storage behavior. Boolean grids can be returned from functions and stored in record fields; record construction, copying and replacement keep independent snapshots of borrowed grids. Thread-pool submissions and awaits copy each boolean grid and its rows. Boolean-grid local declarations and reassignment of locals or mutable parameters deep-copy borrowed grids and transfer owned grid results; direct self-assignment preserves the value. Assigning a borrowed grid to a global also snapshots it, and global replacements retain the previous process-lifetime storage.
- When an array, set, or map literal infers its type, const and mutable members with the same underlying type share one inferred type. For example, `[n, fixed]` infers `int[]` when `fixed` is `const int`, and `{key: fixed}` infers `map<string, int>` when `key` is `const string` and `fixed` is `const int`.
- Const still prevents writes through the source binding. A newly constructed container has its normal mutability and ownership behavior.
- Empty array literals are allowed in a typed context, for example `int[] nums = [];`, `string[] words = [];`, or `box.values = [];` when `values` is an array-valued record field. The field's declared array type determines the empty array's element type. In `int[][]` and `string[][]`, indexed row assignment also supplies that context, so `rows[0] = [];` creates an empty row of the matching element type.
- Empty rows in a typed nested array literal use the row element type, for example `int[][] rows = [[1], []];` creates an empty `int[]` row.
- Indexing: `arr[0]`, with negative indexing like `arr[-1]` (last element) supported for arrays and strings. Array and string subscript indices must have type `int`; const integer indices are accepted. Const strings support the same indexed reads as mutable strings; the selected character remains valid after the source binding leaves scope. For arrays, negative indices count from the end for both reads and writes: `arr[-length(arr)]` refers to the first element. Indexing the sole use of an owned `int[][]` temporary from a direct helper call or array literal copies the selected row before releasing the outer array. Bind that row to a local before iterating it so the owned row remains live through the loop and is released at scope exit. A recognized owned `int[]` or `bool[]` temporary used only for a scalar indexed read is released after index normalization and the element read. A recognized owned `string[]` temporary used only to read one string element is released after the selected string has been copied. That copied result remains valid when stored or returned and is released after a single-use scalar string operation such as printing, measuring its length, testing whether it is empty, hashing, parsing it as an integer, searching it, checking a prefix or suffix, or testing a character predicate. Named, borrowed, global, record-field, const, and otherwise reused receivers remain available to their owners. Indexed rows and records are outside this cleanup behavior.
- Indexed assignment to `int[]`, `bool[]`, `string[]`, or an array of any declared record type, including a zero-field record, requires a value of the array's element type. Const values of the matching type are accepted.
- Array comprehensions build a new array from an expression followed by
  one or more `for name in source` clauses. Add `if` clauses to filter
  items. Each condition must be a `bool`.

  ```tb
  int[] numbers = [-1, 0, 2, 3]
  var squares = [x * x for x in numbers if x > 0]  # [4, 9]
  var pairs = [(i, j) for i in range(3) for j in range(i)]
  # [(1, 0), (2, 0), (2, 1)]
  ```

  Clauses run from left to right like nested foreach loops. An inner
  source is evaluated once for each outer item that reaches it. A false
  condition skips the remaining clauses and the result expression for
  that item. The compiler appends each result directly to the output
  array. An empty source or no matching items yields an empty array.

  Each loop variable is read-only and local to the comprehension. Its
  type comes from the source, so give empty arrays an element type before
  using them as sources. The result expression determines the array's
  element type. Sources follow ordinary foreach iteration order.

- `take`, `drop`, `windows`, `chunks`, `pairwise`, `enumerate`, `zip`,
  `combinations` and `permutations` also accept the input as the first
  argument in a direct call. For example, `windows(values, 2)` is equivalent
  to `values.windows(2)`. Direct calls preserve lazy iteration in the same
  `for` loops as their method forms.
- One-dimensional arrays and strings support the following methods. String
  positions follow ordinary string indexing and slicing.
  - `take(n)` returns the first `n` items. `drop(n)` returns the rest.
    Counts above the length clamp to the length. Negative counts raise an
    exception. Both also work on `int[][]`, `bool[][]` and `string[][]`.
  - `windows(n)` returns all full slices of width `n`, moving one position
    at a time. `chunks(n)` returns consecutive non-overlapping slices and
    keeps a shorter final slice. Both require a positive integer width,
    even for empty inputs. Empty inputs produce no slices.
  - `pairwise()` returns an array of adjacent tuples in input order. Fewer
    than two items produce an empty array.
  - These methods leave the input unchanged. Slices use the ownership
    rules below. Each window or chunk has its own storage, including when
    windows overlap. Decimal windows and chunks have type `num[][]` and
    preserve each element's scale. Pairs use ordinary tuple value semantics.

  ```tb
  int[] values = [1, 2, 3]
  print(values.take(2))    # [1, 2]
  print(values.drop(2))    # [3]
  print(values.windows(2)) # [[1, 2], [2, 3]]
  print(values.chunks(2))  # [[1, 2], [3]]
  print(values.pairwise()) # [(1, 2), (2, 3)]
  ```

- One-dimensional arrays and strings support `combinations(n)` and
  `permutations()`. Each result selects distinct **positions** in the input.
  Equal values at different positions can produce repeated results.
  - Combinations select `n` positions in increasing order. A negative size
    raises `combinations: negative size`. A size above the input length
    produces no results. Size zero produces one empty result.
  - Permutations use every position once. Empty input has one empty permutation.
  - Both visit index sequences in lexicographic order, regardless of the
    values at those positions. Array inputs yield fresh arrays. Strings
    yield strings using ordinary string indexing.
  - A direct foreach loop takes a snapshot of the input and builds one
    result at a time. Use this form to stop early with `break`. Other
    expressions collect all results into an array, which can be very large.

  ```tb
  print('abc'.combinations(2))  # ['ab', 'ac', 'bc']
  print([2, 1].permutations())  # [[2, 1], [1, 2]]
  for (const (a, b) : [1, 2, 3].combinations(2)):
      print(a + b)              # 3, 4, 5
  ```

- Slice notation with `[]` is supported for both arrays and strings. For example, `nums[1:3]` gives a subarray, and `text[2:5]` gives a substring. Open-ended, omitted-start, and negative-end slices are supported, e.g. `arr[1:]`, `text[:3]`, `text[:-1]`.
  - Every explicit slice bound must have type `int`. Const integers are accepted; values of other types produce a compiler diagnostic before LLVM generation.
  - Runtime slices of `int[][]`, `bool[][]`, and `string[][]` copy the selected outer range and each row into an independent mutable result. This also works with const sources, so changing a selected row does not change the source. String values in copied rows may be shared because strings are immutable.
  - Negative start and end bounds count from the end before being clamped, following Python-style exclusive semantics. For example, `nums[-3:-1]` selects the middle two elements, and `nums[:-1]` drops the last element.
  - Example (array): `int[] nums = [1, 2, 3, 4]; int[] mid = nums[-3:-1];  // [2, 3]`
  - Runtime slices of `bool[]` also return independent mutable arrays, including when the source is const; changing either array leaves the other unchanged.
  - Runtime slices of one-dimensional declared-record arrays return a new array. Owned entries are cloned; borrowed entries remain borrowed, matching `copy(Record[])`. Slicing does not modify the source, and a sole-use owned temporary source is released after the selected entries have been copied.
  - Runtime slices of `int[]` and `string[]` are owned independent arrays. Discarded slices release their storage, while returning a slice or storing it in a record transfers ownership without an extra snapshot. String elements retain their normal shared immutable values.
  - When an owned `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, `string[][]`, or one-dimensional declared-record-array temporary is used only as the source of a slice, the source is released after the slice has been created. The slice remains independently owned; named, borrowed, global, field, and otherwise reused sources remain available to their owners.
  - Example (string): `string s = 'hello'; string sub = s[1:4];  // 'ell'`
- Function-local `int[]` declarations and reassignment copy borrowed arrays, including const arrays, parameters, globals, indexed rows, and record fields. Mutating the copy leaves its source unchanged. Owned array literals and call results transfer into the local binding. Record construction and field replacement snapshot borrowed `int[]` arrays, and record cloning copies owned `int[]` fields; owned array temporaries transfer into the field. Returning an `int[]` field from a local record snapshots it before the record is released, while returning an owned local array transfers it directly to the caller.
- Function-local `set<int>` and `set<string>` declarations and reassignment copy borrowed sets, including const bindings, parameters, globals, and record fields. Mutating the copy leaves its source unchanged. Owned set literals and call or method results transfer into the local binding. Direct self-assignment remains valid. String-set copies own their stored strings independently, and indexing retains the selected string so it remains valid when the receiver is a temporary set.
- Built-in array sort results borrow their receiver, including when sorting rows. Comparator-free `int[]`, `num[]` and `bool[]` sorts order values ascending (signed integer order for `int`, `false` before `true` for `bool`); comparator-free `string[]` sort uses ascending bytewise lexicographic order. Assigning a sort result back to that same local or parameter is redundant because `sort()` already mutates the receiver in place; the compiler keeps the receiver's current owner. Record-field replacement uses the normal array snapshot path. Indexed row replacement in `int[][]` and `string[][]` also snapshots a borrowed row before releasing the old slot, so forms such as `rows[i] = rows[i]` and `rows[i] = rows[i].sort(compare)` keep valid independent rows. The replacement row must have the matching `int[]` or `string[]` type; a bare empty literal such as `rows[i] = [];` receives that type from the target. Owned row literals and call results transfer into the slot.
- Function-local `bool[]` declarations and reassignment also copy borrowed arrays, including const arrays, parameters, globals, and record fields. Mutating the copy leaves its source unchanged. Owned array literals and call results transfer into the local binding.
- Native record-field replacement for `string`, `int[]`, `bool[]`, `string[]`, `int[][]`, `string[][]`, maps, declared records with fields, `set<int>`, and `set<string>` prepares a borrowed value according to its type-specific copy or retain behavior before releasing the old owned field. Managed strings are retained and unmanaged strings are copied; owned literals and call results transfer into the field. This keeps direct self-assignment valid. String elements inside copied arrays may share their immutable values.
- Constructing a record with a `set<int>` or `set<string>` field snapshots a borrowed set, so later mutation of the source does not change the field. Owned set literals and call results transfer to the field. Replacing a set field prepares the new value before releasing the old one, including for direct self-assignment; copying a record clones its owned set fields.
- Returning a `set<int>` or `set<string>` parameter, global, record field, or other borrowed value makes an independent set before local owners are cleaned up. An owned local transfers to the caller; a local that holds a borrowed alias is copied when returned. Owned literals and call results transfer directly.
- A bare empty set literal can be returned directly from a function declared `set<int>` or `set<string>`; for example, `set<string> empty(): return {}`. The declared return type supplies the empty literal's type.
- Assigning to a global `set<int>` or `set<string>` snapshots borrowed locals, parameters, record fields, and other globals before their owners can be changed or cleaned up. Owned literals and helper results transfer to the global. Direct self-assignment keeps the existing global value; replacing a global continues to retain its previous value under the existing global lifetime policy.
- Function-local `string[][]` declarations and reassignment copy borrowed arrays by cloning the outer array and its child `string[]` arrays. Strings remain shared immutable values. Owned literals and call results transfer into the local binding.
- Function-local `int[][]` declarations and reassignment copy borrowed arrays by cloning the outer array and its child `int[]` arrays. Owned literals and call results transfer into the local binding.
- After an ordinary tb function call returns normally, the caller releases recognized owned `string`, `record`, `int[]`, `bool[]`, `string[]`, `int[][]`, or `string[][]` temporaries passed as arguments. String producers include concatenations and supported direct tb call or UFCS method results; recognized record producers are direct constructors, direct tb function calls, and ordinary user-defined UFCS methods returning a declared record; array producers include literals, supported slices, and existing supported tb call and method results. Cleanup applies to direct calls and UFCS calls that resolve to tb functions, including void calls and calls that return a scalar, record, string, or array. Borrowed locals, parameters, globals, and fields remain available to their owners. Record cleanup releases the record's owned fields. Returned values remain valid after argument cleanup, including a returned string that aliases its string argument and record or array results containing that argument. A constructor call itself is outside this ordinary-call cleanup path. Recognized array method-result producers include `string.split()`, `split_lines()`, and supported array results from ordinary user-defined UFCS methods, in addition to existing map `keys()`/`values()` handling. Built-in `int[]` and record-array `sort()` results alias their receiver. A named-comparator built-in `int[] sort()` result is typed as borrowed even when a user function shares its name; binding or returning that result follows the normal `int[]` snapshot rules.
- A direct or UFCS call can release a single-use record-array temporary when the compiler verifies that the callee keeps no reference to it. The array can be an inline literal of fresh record constructors or the result of a function that directly returns such a literal. The callee can take additional `int`, `bool` or `num` arguments, including an integer index.
- Supported single-block functions can read and update scalar fields. For example, `make_items().read_id(1)` qualifies when `read_id` returns `items[index].id` and `id` is an integer. A chain of wrappers also qualifies if each wrapper only forwards its sole array parameter and the last function passes the scalar-returning checks. The compiler stops at a cycle or an unverified call.
- The caller can release the temporary after the callee prepares an independent return value from the array parameter, an indexed record, or its `string` or `int[]` field. Borrowed arrays remain with their owners. A function may replace a `string` or `int[]` field with a matching literal or another such field from the same array. The compiler checks that the replacement copies the borrowed value or transfers a fresh array before releasing the temporary. Stores into other containers and arbitrary aliases remain outside this rule. If a later argument throws, the caller also releases the qualifying temporary.
- When a direct or UFCS tb call unwinds to an active exception handler, the caller releases recognized owned string, record, and one- or two-dimensional `int`, `bool`, and `string` array arguments. If a later argument throws, earlier owned arguments are released in reverse order. This includes throws inside a later ternary branch or short-circuit condition. Borrowed and moved values are excluded.
- When a later operand calls a function that throws, the same cleanup applies to completed fields of a record constructor, elements of a string array, primitive grid or record array literal, and the left operand of string concatenation. For example, if `load_tag()` throws in `[prefix + '-', load_tag()]`, tb releases the temporary string and leaves `prefix` intact. This rule covers individual owned record elements. Whole record-array arguments follow the narrower query rules above. Foreign resources have separate ownership rules.
- Map and set literals follow the same rule. If a later call throws, tb releases earlier owned keys, values and set elements in reverse order, including nested maps and record arrays used as map values. For example, in `{prefix + '-1': load_tag()}`, the temporary key is released if `load_tag()` throws. Borrowed keys and values remain with their owners.
- Built-in and foreign calls use their own cleanup paths. Unwinding a tb call does not close foreign handles or invoke foreign destructors. Code that acquires an external resource must arrange its release on both success and failure.
- For native `int[]`, `bool[]`, and `string[]`, a recognized owned array temporary used only as the receiver of a scalar `contains(...)`, `index_of(...)`, `in`, or `not in` query is released after the query has read it. The boolean or index result remains available, and a managed string needle remains valid for later use. Named, borrowed, global, field, and otherwise reused arrays remain with their owners.
- Returning `int[][]` or `string[][]` snapshots a borrowed parameter, global, or record field before local cleanup. Returning an owned local transfers it to the caller; nested array structure is independent while immutable strings are shared.
- `copy(array)` and `array.copy()` return an independent mutable snapshot for `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]`. For one-dimensional arrays of a declared record type, they return a new owned array, clone owned record elements, and preserve borrowed record elements as borrowed aliases; higher-rank record arrays are unsupported. Nested array copies clone both array structure levels, and record fields follow the existing record-clone ownership rules. Const sources are accepted.
- A copied array can be queried or copied again in the same expression. For example, `make_values(seed).copy().sum()` sums a snapshot of an `int[]` result, and `flags.copy().sum()` counts the `true` values in a `bool[]` snapshot.
- `all`, `any`, `count` and `sum_by` accept the array as the first argument
  in direct calls. For example, `count(values, n -> n > limit)` is equivalent
  to `values.count(n -> n > limit)`.
- `values.all(predicate)` and `values.any(predicate)` accept a named function,
  an expression lambda, or a block lambda on `int[]`, `bool[]`, `string[]`,
  record arrays, and grids of those types. The predicate takes one element
  (a whole row for a grid) and returns `bool`. A block must return on every
  path. Lambda parameter types can be inferred, and lambdas can capture
  visible `int`, `bool`, and `string` values.
  For example, `distances.all(d -> d == first)` checks that every distance
  matches `first`, `items.any(item -> item.active)` tests a record field,
  and `rows.all(nonempty)` can call `bool nonempty(const int[] row)`.
  Use a distinct name for each named predicate. Predicates can nest, as in
  `rows.any(row -> row.all(x -> x > 0))`.
  Predicates run in array order. `all` stops at the first false result, and
  `any` stops at the first true result. An empty array yields true for `all`
  and false for `any` without calling the predicate.
- `values.count(predicate)` returns the number of items for which the
  predicate returns `true`. `values.sum_by(f)` adds the integer or decimal
  returned by `f` for each item. A decimal selector may capture decimal
  values. Its result is a `num`, including `0.0` for an empty input.
  Integer sums and counts return `0` for an empty input. They accept the same array and grid receivers, callback
  forms and scalar captures as `all` and `any`. Each visits the items once
  in order without building a filtered or mapped array. If the callback
  throws, iteration stops and the exception propagates.

  ```tb
  string[] words = ['red', '', 'green']
  print(words.count(word -> !word.is_empty()))  # 2
  print(words.sum_by(word -> word.length()))    # 8
  ```

- Runtime arrays are heap-backed when mutation or runtime flow requires it. Helpers: `push`, `pop`, `insert`, `remove_at`, `clear`, `sort`, `map`, `filter`, and `flat_map`.
- `destination.extend(source)` or `extend(destination, source)` appends the elements of a matching array in order and returns `void`. The statement `destination += source` performs the same mutation. A self-extension appends the original elements once. Appended managed elements follow the same ownership rules as `push()`.
  - For `int[]`, `bool[]`, `string[]`, record arrays and the three grid types
    (`int[][]`, `bool[][]`, `string[][]`), both forms check the combined length
    before appending. If the result would exceed 2,147,483,647 elements, the runtime aborts.
    Integer and boolean arrays use a bulk copy. String arrays retain managed
    strings and copy borrowed strings so either array can be cleared independently.
    Record arrays and grids reserve space once and clone each appended record or row.
- `array.push(value)` requires exactly one value whose type matches the array element type. This is supported for `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, `string[][]`, and arrays of any declared record type, including zero-field records; const values of the matching type are accepted. Native `int[]`, `bool[]`, and `string[]` lengths are limited to `2147483647`; growth checks the limit before increasing the length and aborts if required storage cannot be allocated. Their constructors also abort on invalid negative lengths or failed required allocations; an empty `bool[]` does not require backing storage. String-array growth doubles capacity without exceeding the length limit, and splitting a string into characters aborts if its length exceeds that limit. Integer-array `insert` and integer priority-queue `push` use the same checked growth path. Array `push` resolves to the built-in method even when a user function has the same name; scalar and record-field UFCS calls can still resolve to a same-named user function.
- `filter` keeps the elements whose predicate returns `true` and returns a new array of the same item type.
- Priority queues support `int`, `bool`, `num`, `string`, declared records,
  arrays and grids.
  Use `values.create_prio_q(compare)` or `create_prio_q(values, compare)`.
  A named comparator takes two parameters of the item type and returns an
  `int`. Negative puts the left item first. Ties preserve insertion order,
  including the order of the initial values. For `bool`, `string` and `num`,
  use a named comparator. An empty literal can infer these types from it.
  A `prio_q<num>` accepts a literal or a named `num[]`. It copies the
  initial values so subsequent array edits leave the queue unchanged.

  ```tb
  int shortest(string a, string b):
      return a.length() - b.length()

  int main():
      string[] words = ['peach', 'fig']
      prio_q<string> pending = words.create_prio_q(shortest)
      pending.push('pear')
      print(pending.pop())  # fig
      return 0
  ```

- Both queue families accept arrays and grids of `int`, `bool`, `string`
  or a declared record. Insertion takes a snapshot, including borrowed
  rows and records. Later changes to the source do not affect the queue.
  A priority queue's `peek()` returns a separate copy. Removing an item
  transfers it to the caller. The queue releases remaining items when its
  last binding goes away. Copying costs time proportional to the data copied.
- Use a named comparator for array and grid items. For `prio_q<int[]>`,
  pass an `int[][]` or a list of rows. For `prio_q<int[][]>`, pass a literal
  list of grids, such as `create_prio_q([grid], compare_grids)`. An empty
  list uses the comparator's parameter type. Standalone three-dimensional
  arrays are unsupported.

  ```tb
  int shortest_row(int[] a, int[] b):
      return a.length() - b.length()

  int main():
      int[][] rows = [[1, 2], [3]]
      prio_q<int[]> pending = rows.create_prio_q(shortest_row)
      queue<int[]> ordered = []
      ordered.push(pending.pop())
      print(ordered.pop_left())  # [3]
      return 0
  ```

- Integer and record arrays also support inline comparators. For records,
  `items.create_prio_q((a, b) -> a.priority - b.priority)` pops the lowest
  priority value first. Reverse the operands for the highest first. The
  field must be an `int`. Both parameter types can be inferred or explicitly
  declared to match the element record. Invalid named comparator signatures
  and invalid inline fields produce a compiler diagnostic.
- The binary heap copies its input in linear time. Later changes to the
  source array do not change the queue. Use `pq.push(value)` to insert,
  `pq.peek()` to inspect the next item and `pq.pop()` to remove it. Push is
  amortized logarithmic and pop is logarithmic. Use `pq.length()` and
  `pq.is_empty()` to query the queue. These operations also accept direct
  calls such as `pop(pq)`. A matching user-defined `peek` takes precedence.
- Empty priority queues return zero for numbers, `false` for booleans,
  an empty string for strings, empty arrays or grids for those item types,
  and null for records. Check `is_empty()`
  before reading record fields. A peeked record is an independent deep
  copy. A peeked string stays valid after removal. If allocation of the
  queue header fails, construction aborts before copying or sorting.
- For known arguments to calls that resolve to named tb functions, `prio_q<T>` must match the parameter's complete queue type, including its element type. Const-qualified matching queues are accepted; different element types, nominal record types, or queue/non-queue pairs are rejected before LLVM generation. Existing unknown and untyped-array argument handling is unchanged.
- `fill(array, value)` and `array.fill(value)` replace every element in a mutable `byte[]`, `int[]`, `bool[]`, or `string[]`, preserve the array length, and return `void`. For mutable `int[][]`, `bool[][]`, and `string[][]`, the value is a matching row copied independently into every slot; later row or source changes do not affect the others. The input row is copied before replacement, so it may alias a row in the destination grid. Empty outer arrays are unchanged, and typed empty rows are supported. Const scalar and row values are accepted, while const array receivers cannot be mutated. String values retain their immutable text safely, including when the value aliases an array element being replaced. A user-defined function named `fill` takes precedence.
- For `Record[]` and `Record[][]`, each slot receives an independent deep copy of the record or row, including mutable array fields. For example, after `items.fill(items[0])`, changing `items[0].ids` leaves the other records unchanged. Use `rows.fill([])` to replace each row with a separate empty record array.
- `import union_find;` provides mutable disjoint sets for dense integer IDs. Create a set with `union_find_new(count)`, query its representative with `union_find_find(parents, item)`, and merge two sets with `union_find_union(parents, left, right)`, which returns `true` only when it merges distinct components. `union_find_connected(parents, left, right)` checks connectivity, and `union_find_component_size(parents, item)` returns a component's size. Negative counts throw `union_find: count must be non-negative`; invalid IDs throw `union_find: index out of range`. The returned `int[]` is mutable module state: keep it intact and use the module functions to operate on it. The implementation stores negative component sizes at roots and parent IDs elsewhere, merges by size, and compresses paths during find/query operations.
  - `union_find_component_count(parents)` counts the current components with one linear scan. It accepts read-only bindings, leaves the array unchanged, and returns `0` for an empty set of IDs. The UFCS form is `parents.union_find_component_count()`.
  - `union_find_component_sizes(parents)` returns a new array with one size per component, ordered by ascending representative ID. The query scans the parent array once, accepts read-only bindings, and returns an empty array for an empty set of IDs. The UFCS form is `parents.union_find_component_sizes()`.
  - `union_find_component_members(parents, item)` returns a new array of IDs in ascending order for the component containing `item`. It accepts read-only bindings and walks each ID's parent chain without compressing it. An invalid item raises `union_find: index out of range`. The UFCS form is `parents.union_find_component_members(item)`.
  - `parents.union_find_representative(item)` returns one current representative from a read-only or mutable binding without compressing the parent chain. An invalid item raises `union_find: index out of range`.
  - `parents.union_find_connected_readonly(left, right)` tests whether two items share a component without compressing either parent chain. It accepts read-only bindings and checks both item IDs.
  - `parents.union_find_component_size_readonly(item)` reads the size of the item's component without compressing its parent chain. It accepts read-only bindings and raises `union_find: index out of range` for invalid item IDs.
  - `parents.union_find_representatives()` returns a new array indexed by item ID. Each entry contains that item's current representative ID. The query accepts read-only bindings, leaves parent links intact, and returns an empty array for an empty set of IDs.
  - `parents.union_find_components()` returns an independent `int[][]` snapshot of all components without compressing parent chains. Each row lists members in ascending ID order. Rows are ordered by their smallest member.
  - `parents.union_find_union_all(edges)` merges a batch of pairs from an `int[][]` and returns the number of successful merges. Every row must contain two valid item IDs. Validation completes before any merge. Repeated edges and self-loops do not increase the count.
- `sort` is in-place and mutates the target array. It accepts either a named comparator function `int compare(T a, T b)` or an inline comparator lambda `(T a, T b) -> ...`, where negative means left-first, zero means equal, and positive means right-first.
- `map` transforms each element with a single-parameter lambda and returns a new array of the lambda result type. Prefer it over hand-written “create result, loop, push” helpers when one array maps directly to another.
- `flat_map` transforms each element into an array and flattens one level. Both `int[]` and `string[]` receivers accept expression and block callbacks returning `int[]`, `string[]` or `bool[]`. For example, `numbers.flat_map(n -> [n < 0, n > 0])` produces two flags per number in input order. The specialized `range(n).flat_map(i -> edges_for_point(points, i))` graph helper also supports `Edge[]` results.

9. Records and fields

- Access: `r.field`.
- Field writes and reads lower to runtime heap-backed record values when needed.
- Assignments to fields declared as `int`, `bool`, `num`, `string`, `int[]`, `bool[]`, `string[]`, `int[][]`, `string[][]`, maps, or any declared record type require a matching value type; const-qualified values are accepted. A bare empty array assigned to an array field receives the field's declared type.
- Declared record fields support `int[]`, `bool[]`, `string[]`, `int[][]`, and `string[][]`; declaring a record emits the runtime helpers needed by those fields even when no instance is constructed.
- Global record initializers support `int[]`, `bool[]`, `string[]`, `int[][]`, and `string[][]` fields, including nested record fields. Their runtime initializers run before `main`; globals keep process lifetime.
- Record construction, cloning, and field replacement snapshot borrowed `int[][]` and `string[][]` values, including when a field is assigned to itself. Nested array structure is independent; immutable strings remain shared. Owned array temporaries transfer into fields.
- Const record bindings allow field reads, including nested record fields and array-valued fields; the binding remains protected from direct field writes.
- Record names follow normal identifier rules, including lowercase and underscore-prefixed names.

10. Compile-time vs runtime evaluation

- Many helpers and expressions are folded at compile time when inputs are compile-time constants:
  - `to_int(...)` may resolve at compile time for constant string inputs; native `to_num(...)` runs at runtime.
  - `substring(...)`, `split(...)`, `trim()` may fold at compile time for constant strings.
  - Record string fields that depend on runtime values are evaluated at runtime, including repeated reconstruction such as `box = Box(box.text);`.
  - Nested record fields that depend on runtime values remain runtime values when their containing records are repeatedly reconstructed, including field reads through function parameters.
  - Integer and boolean record fields that depend on their own prior runtime values, including repeated reconstruction, remain runtime values. Acyclic scalar expressions continue to fold after such values are evaluated.
- File IO is always runtime:
  - `read_lines(path)` always reads `path` when the compiled program runs.
  - `read_file(path)` always reads `path` when the compiled program runs.
  - `list_dir(path)` always reads the directory at runtime.
  - `walk_dir(path)` always traverses the directory tree at runtime.
  - `write_all(path, text)` writes `text` without adding a newline. Regular files are opened with mode `wb`. The exact path `/dev/stderr` writes to the inherited standard error stream.
  - `append_all(path, text)` always opens `path` with mode `ab` and writes `text` without adding a newline, preserving existing contents and creating a missing path.
  - `remove_path(path)` removes the path entry at runtime, and `rename_path(source, destination)` renames it using POSIX filesystem calls.
  - The compiler emits the file path string, not the file contents, into the generated LLVM.
  - Missing `read_file` and `read_lines` inputs, `list_dir` and `walk_dir` traversal errors, and file read errors report an operation and path, such as `read_lines: unable to read input.txt`; inside a `try` block the same message can be caught as an exception, and an uncaught error exits with status 1. Failed reads and directory scans discard partial results; file reads close their stream once. `write_all` reports `write_all: unable to write <path>` when opening, writing, or closing fails; a `try` block can catch that message, while an uncaught failure prints it and exits with status 1. After a successful open it closes the file once, including when writing fails. `remove_path` and `rename_path` report their operation and paths on failure and can also be caught with `try` / `catch`.
  - `open(path)` opens a file for writing and raises `open: unable to open <path>` if opening fails; an uncaught failure prints that message and exits with status 1. Use `read_file` and `read_lines` to read files, `list_dir` for immediate names, and `walk_dir` for recursive paths. Call `close(file)` when finished. `write_line` and `write_lines` report write failures and stop at the first failed operation; `close` reports flush and close failures and consumes the handle even when it raises.
- Const enforcement is compile-time and applies to the binding:
  - reassigning a `const` variable and direct writes through its array, map, set, or record target are rejected during compilation
  - known mutating array, set, and priority-queue operations through a `const` binding are rejected, including UFCS and free-function forms
  - const maps support the same read operations as mutable maps, including indexed value reads, key membership, and `keys()` / `values()`
  - passing a const value to an arbitrary user function does not make that function's parameters const
- When values are not known at compile time, corresponding operations lower to runtime helpers and library calls.
- Local declarations and reassignment transfer owned `int[]`, `bool[]`, `string[]`, `int[][]`, `string[][]`, map, and record temporaries. Assigning a managed local directly to itself preserves its existing value and ownership. Borrowed values keep their existing copy behavior, and reassignment to a different value releases the previous owned local value. Record fields of type `bool[]`, `int[][]`, and `string[][]` are independent snapshots when constructed, replaced, or cloned. Returning a `bool[]`, `int[][]`, or `string[][]` field from a local record also returns an independent snapshot. Returning an owned local array or slice transfers it to the caller, including a const local.
- Returning a borrowed record-array value snapshots the array before local cleanup, including a field from a local record or a local alias borrowing another value. Owned record-array literals, calls, and local values transfer to the caller. The existing record-array clone preserves borrowed elements and clones owned records using the normal record-field ownership rules.
- Assigning a borrowed one-dimensional array of a declared record type to a matching global snapshots its array storage before storing. It follows the existing record-array clone rules: owned records and their managed fields are cloned, while borrowed record elements remain shared and keep their existing lifetime requirements. Owned literals and call results transfer. Global array storage retains its existing process lifetime, and replacing a global does not release its previous array.
- Assigning a borrowed `int[]`, `bool[]`, `string[]`, `int[][]`, or `string[][]` to a matching global snapshots it before storing, using the existing type-specific array clone. Nested arrays copy their rows; immutable strings retain their existing sharing behavior. Owned literals and call results transfer, and direct self-assignment does not add a clone. Global array storage retains its existing process lifetime, and replacing a global does not release its previous array.
- Assigning a borrowed string, supported native map, or declared record to a matching global prepares it using the existing type-specific retain, copy, or clone behavior before storing. Owned expressions transfer, and direct self-assignment does not add a clone. Global values retain their existing process lifetime; replacing a global does not release its previous value. This does not broaden recursive composite or borrowed-element lifetime semantics.
- When the source type is known, local `int`, `bool`, `num`, and `string` declarations and simple assignments require a value of the matching type. An `int` value may initialize or replace a `num` local and is materialized as a `num`; `exception` and enum values keep their normalized string-backed representation. Const-qualified values are accepted. Compound assignments retain their existing behavior.
- Results from `string.split()` and `split_lines()` and array values returned by ordinary user-defined UFCS methods are owned. They transfer when stored, returned, or inserted into nested arrays, and release when dropped or borrowed by a normal user function call. Built-in `int[]`, `string[]`, and record-array `sort()` operations mutate and return their receiver.

11. Built-in calling and printing

- `print(...)` is a built-in function, not a keyword.
- `print(graph)` displays a `map<int, int[]>` in insertion order, for example
  `{2: [3, 5], -1: []}`. Replacing a value keeps its key in place. Empty maps
  display as `{}`.
- Native string concatenation and in-place append terminate the program if the
  required allocation size is out of range or storage cannot be allocated.
- Integer printing uses `printf` with `%lld\n` via an emitted LLVM format string.
- `print(value)`, `value.to_string()`, and `to_string(value)` use the same
  representation. Only `print` adds a newline. With a string on either side,
  `+` converts the other operand automatically. For example, `'Graph: ' + graph`
  and `graph + '!'` both use the map representation above.
- Arrays use brackets. Sets and maps use braces. Records show their type and
  named fields in declaration order. Nested strings use single quotes.
  Formatting a collection leaves it intact and follows its iteration order.
  A FIFO queue displays front first. A priority queue displays its heap array
  with the next item first. The remaining items need not be sorted.
- Resource handles display their type, such as `<file>`, `<thread_pool>`, or
  `<future<int>>`. Formatting a future does not wait for its result.
- A runtime string concatenation produces an owned string value. The compiler releases owned string operands after copying their text into the independent result; borrowed operands remain available to their owners. Returning the result transfers it to the caller, while an unused result is released when its expression is dropped.
- When both operands refer to the same string, as in `text = text + text`, the original contents are duplicated.
- `print` releases a recognized owned string temporary after writing it when the print is its only use in the producing block. Named, borrowed, const, global, record-field, moved, or reused strings remain with their owners.
- A recognized owned string temporary used only by an index is released after producing the independent character result; borrowed receivers remain with their owners.
- String `==` and `!=` compare by content. A recognized owned string temporary used only by the comparison is released after `strcmp` and the boolean result are computed. This includes owned helper results and copied string-array elements; named, borrowed, moved, reused, and otherwise owner-held strings remain with their owners.

12. Error reporting

### Runtime stack traces

Compile with `./tb.sh --trace program.tb -O2` or pass `--trace` to the LLVM
compiler before the source path. Run the resulting executable normally.
The compiler includes function names and source positions in the executable
and tracks calls per thread. Ordinary builds omit this instrumentation.

For example, if `main` calls `parse_count` and an integer conversion fails,
the program prints the error followed by the most recent call first:

```text
to_int: invalid integer
Stack trace:
  at parse_count (counts.tb:2:5)
  at main (program.tb:4:5)
```

- Locations identify the enclosing statement or initializer, including in
  imported files. Generated code may have only a function name. Multiple
  calls in one statement can share a position.
- An uncaught exception or a fatal check in generated LLVM prints the trace
  to standard output. The original termination behavior is preserved.
  Caught exceptions keep their original message and print no automatic trace.
- A trace describes the current thread. An exception propagated through a
  future is reported at the awaiting call. Traces do not cover native crashes,
  stack exhaustion or foreign library failures outside the generated checks.
- Beyond 256 frames, the trace shows the current function and the outermost
  256 frames with an omission marker.

### Other diagnostics

- Lexer and parser errors include exact line and column. Runtime errors print a diagnostic and exit non-zero when uncaught; the message format depends on the failing operation.
- The self-hosted compiler writes generated LLVM before resolving all foreign-module build metadata. A later metadata failure can leave LLVM in the requested output path, so output preservation is not guaranteed for every compiler failure.
- The `raylib` foreign module searches Homebrew roots under `/opt/homebrew/opt/raylib` and `/usr/local/opt/raylib`. Set `TB_RAYLIB_ROOT` to override discovery; the bundle does not include raylib or its external dependencies.
- The compiler checks raylib argument counts and types at the call site before generating LLVM. For example, `raylib.DrawTextureSized(texture, x, y, width, height, tint)` requires six integers, including the texture handle and tint.
- `raylib.DrawTextureRegion(texture, sx, sy, sw, sh, x, y, width, height, tint)`
  draws a rectangular part of a texture scaled to the destination rectangle.
  All arguments are integers. Source pixels are measured from the top left
  of the sheet. For example, `raylib.DrawTextureRegion(sheet, 48, 0, 48, 48, 10, 20, 32, 32, raylib.WHITE)`
  draws the second 48-pixel tile at (10, 20) at 32 by 32 pixels. Invalid handles,
  out-of-bounds source rectangles and nonpositive sizes draw nothing. The call
  returns void. Load the sheet once and unload it after the last draw.
- `raylib.GetCharPressed()` returns the next typed Unicode code point, or `0` when the input queue is empty. Use it for shortcuts based on characters such as `+` and `-` so they follow the active keyboard layout.
- On macOS, run `TB_RAYLIB_STATIC=1 ./tb.sh program.tb` to link raylib from `lib/libraylib.a` in the selected installation. The executable still uses macOS system frameworks.

13. Standard library (stdlib) reference

The reference below lists supported standard library behavior and typical signatures.

JSON

Use `import './json.tb';` to select a local file named `json.tb`.
`import json;` provides the embedded JSON module. It also imports `strings`.

```tb
import json;

int main():
    var data = json_parse('{"name":"tb","age":42,"items":["x","y"]}')
    string name = data.get('name').as_string()
    int age = data.get('age').as_int()
    for (var item : data.get('items').as_array()):
        print(item.as_string())
    map<string, Json> fields = {}
    fields['name'] = json_string(name)
    fields['age'] = json_int(age)
    print(json_object(fields).json_stringify())
    return 0
```

- `json_parse(text)` validates one complete UTF-8 JSON value and returns a
  `Json`. Malformed input throws a string beginning with `json:`. Byte offsets
  in diagnostics start at zero. Containers may nest up to 128 levels.
- `value.json_kind()` returns `object`, `array`, `string`, `number`, `boolean` or
  `null`. Use `value.is_null()` to check for explicit null.
- `value.keys()` returns object keys in source order. `value.has(key)` checks
  presence, including null values. `value.get(key)` returns the first matching
  member and throws for a missing key. `value.as_array()` returns a `Json[]`.
- Use `as_string()`, `as_bool()`, `as_int()` and `as_num()` for typed access.
  Type mismatches and numeric overflow throw. Integer conversion requires
  integer spelling. Decimal conversion accepts exponents from -1024 to 1024
  within tb's fixed-point limits. Strings decode escapes and surrogate pairs.
  Escaped U+0000 survives serialization but cannot be decoded into a tb string.
- Construct values with `json_string(text)`, `json_int(i)`, `json_num(n)`,
  `json_bool(flag)`, `json_null()`, `json_array(items)` and
  `json_object(fields)` where fields is a `map<string, Json>`.
  Use these constructors or `json_parse` to ensure valid JSON.
- `value.json_stringify()` returns the encoded text. Parsed values retain
  original numeric spelling, escapes and internal whitespace. Accessors scan
  this text on demand, so store a repeatedly used child in a local variable.

Random values

- `import random;` provides `random() -> int`, a uniformly distributed signed 64-bit value from the operating system; `random_below(upper) -> int`, a uniform value in `[0, upper)`; and `random_between(lower, upper) -> int`, a uniform value in `[lower, upper)`. Bounds must be integers with `upper > 0` or `lower < upper` respectively; invalid bounds raise `random: invalid range`. The OS random source can raise `random failed`. The built-in `random_bits() -> int` is the low-level runtime primitive used by the modules.
- The random module also provides `RandomGenerator seeded_random(int seed)` and `int random_next(RandomGenerator generator)` for reproducible sequences. Each generator keeps mutable state; advancing a record updates it, and assigning a generator copies its current state. The sequence uses xorshift64 with left shifts by 13 and 17 and a logical right shift by 7. A zero seed or state is replaced by `-7046029254386353131`, so seed zero shares a sequence with that seed. `random_next_below(generator, upper)` and `random_next_between(generator, lower, upper)` advance that generator and return reproducible values within the same exclusive ranges and with the same invalid-range error as the OS-backed functions. Rejection sampling avoids modulo bias over the nonzero xorshift state cycle, including intervals wider than the largest positive `int`. These deterministic values are not cryptographically secure.
- `random_shuffle_ints(generator, values)` shuffles a mutable `int[]` in place using the supplied seeded generator. It uses backward Fisher-Yates and the same bounded draws as `random_next_below`. Empty and single-element arrays leave the generator state unchanged.
- `generator.random_shuffle_strings(values)` shuffles a mutable `string[]` in place. It uses the same draw sequence as the integer shuffle for arrays of the same length.
- `generator.random_sample_indices(population, count)` returns `count` distinct indices from `[0, population)` in draw order using the seeded generator. Storage grows with the sample size. A zero count returns an empty array without advancing the generator. A negative count or a count above the population raises `random: invalid sample size` before any draw. When only one index remains, it is selected without a draw.
- `generator.random_sample_ints(values, count)` returns a new array of sampled values in draw order and accepts read-only `int[]` inputs. It samples distinct positions, so equal values at different positions can both appear. Limits, errors, and generator advancement follow `random_sample_indices`.
- `generator.random_sample_strings(values, count)` samples distinct positions from a `string[]` with the same rules. The new array keeps the sampled strings alive after the source array is changed or goes out of scope.
- `import uuid;` provides `uuid() -> string`, a newly owned lowercase UUID v4; `Uuid uuid_parse(string text)`; `string uuid_format(Uuid value)`; and `bool uuid_is_valid(string text)` (also available as `text.uuid_is_valid()`). `Uuid` stores the first and last eight bytes as signed 64-bit `high` and `low` words in network order. Parsing accepts exactly 36 ASCII bytes in canonical `8-4-4-4-12` hexadecimal form, with case-insensitive digits; invalid input raises `uuid: invalid format`. Formatting emits lowercase canonical text for every pair of 64-bit words. Parsing and validation accept nil values and do not restrict version or variant bits. The UUID module imports `random` to generate values; random functions are therefore also available. Both modules are embedded in the compiler, so no separate files are needed at runtime; the name `uuid` is reserved as a built-in module import.
  - `uuid_version(value)` reads the raw version nibble as an integer from 0 to 15. `uuid_has_rfc_variant(value)` checks whether the two leading variant bits are `10`, as set by `uuid()`. Both accept a `Uuid` and support UFCS.
  - `left.uuid_compare(right)` compares two parsed UUIDs in network byte order and returns `-1`, `0`, or `1` for less than, equal to, or greater than. Use `uuid_compare` as a comparator for arrays of `Uuid`.

Process execution

- `import process;` provides `ProcessResult run_process(string[] argv)`,
  `ProcessResult run_process_with_environment(string[] argv,
  string[] environment)`, `ProcessResult run_process_with_input(string[] argv,
  string input)`, and
  `ProcessResult run_process_in_directory(string[] argv,
  string working_directory)`. The corresponding deadline forms are
  `run_process_with_timeout(argv, timeout_ms)`,
  `run_process_with_input_and_timeout(argv, input, timeout_ms)`, and
  `run_process_in_directory_with_timeout(argv, working_directory, timeout_ms)`.
  Each executes the argument vector directly without a shell and searches
  caller's `PATH`, capturing stdout and stderr separately. On Windows, the
  quoted command line must fit in 32,767 UTF-16 code units, including spaces,
  escape characters and the terminating NUL.

  By default the child inherits the caller's environment. The environment form replaces it with the
  supplied `NAME=VALUE` entries; use unique names. A supplied `PATH` is visible
  to the child but does not change executable lookup for that invocation.
  Calls without supplied input inherit stdin, while the input forms supply the
  input string followed by EOF. Calls without a supplied
  working directory inherit the caller's directory; the directory forms start
  the child in the supplied directory, resolved relative to the caller's
  current directory. The caller's directory is unchanged. The directory option
  is supported on macOS 26 and newer, and glibc Linux 2.29 and newer. Empty
  input is valid; a child may consume only a prefix of it.

  A timeout is a nonnegative number of milliseconds measured from successful
  spawn through output capture. Zero allows no child runtime. When a deadline
  expires, tb sends `SIGKILL` to the child's process group, waits for the direct
  child, and returns output captured so far. Timed calls set `timed_out` to
  `true`; untimed calls set it to `false`. `exit_code` uses the ordinary exit
  status, or the negative signal number when the child is terminated by a
  signal. A timeout is a result state, not an exception. Negative timeout
  values raise `run_process: timeout must be nonnegative`.

  `ProcessResult` has `exit_code`, `stdout`, `stderr`, and `timed_out` fields.
  A nonzero child exit is a result, not an exception. An empty argument vector
  or empty executable name raises `run_process: empty command`; an empty
  working directory raises `run_process_in_directory: empty working directory`.
  Spawn, input staging (when supplied), or capture failure raises
  `run_process: unable to run <executable>`. Each output stream must fit in
  a tb string, including space for its header and terminator. If a capture
  buffer cannot grow, the runtime discards both partial streams and reports
  a capture failure. Result strings are owned through
  ordinary record field lifetime rules. This synchronous API has no streaming
  input. Captured stdout and stderr retain their original line endings.
  When printing captured text on Windows, use `text.replace('\r\n', '\n')`
  to avoid expanding an existing CRLF twice. The text APIs use tb strings,
  which cannot represent embedded NUL bytes.

- For NUL-delimited stdout, use `run_process_nul(argv)` or
  `run_process_nul_with_timeout(argv, timeout_ms)` from `process`. Both return
  `NulProcessResult(int exit_code, string[] stdout, string stderr, bool timed_out)`.
  Each NUL terminates one record. Consecutive NULs preserve empty records.
  Empty output gives `[]`, and a final delimiter adds no extra record.
  A nonempty unterminated tail is included, even on timeout. Check
  `timed_out` before using a potentially incomplete list. Spaces, tabs,
  quotes, backslashes and newlines within records are preserved. Stderr
  remains text.

  ```tb
  import process;

  int main():
      NulProcessResult files = run_process_nul(['git', 'ls-files', '-z'])
      if (files.exit_code == 0):
          for (string path : files.stdout):
              print(path)
      return files.exit_code
  ```

Core IO and string helpers

- print(value) -> void
  - Print the same text as `value.to_string()` followed by a newline.
  - Native `num` printing and `num.hash()` format decimal scales from zero through 2,147,483,647. Negative scales or scales above that limit abort before formatting. Large scales produce proportionally long output; the general runtime allocation-failure behavior is unchanged.
  - For `int[]`, `string[]`, and `set<int>`, a recognized owned temporary used only by `print` is released after the full container is printed. Named, borrowed, const, global, field, moved, reused, sort-result aliases, and borrowed future-array results remain with their owners.

- list_dir(path: string) -> string[]
  - Return a fresh owned array with the immediate entry names, including hidden
    files and subdirectories, sorted in bytewise lexicographic order. The result
    excludes `.` and `..` and does not recurse. The result is limited to
    2,147,483,647 entries. Open, read, close, size overflow, or allocation
    failures while collecting names raise
    `list_dir: unable to read <path>`; partial results are discarded. A
    same-named user function does not replace this builtin. It uses the host's
    POSIX directory APIs.

- walk_dir(path: string) -> string[]
  - Return a fresh owned array containing every descendant path, including
    files, directories, hidden entries, and symlinks, sorted in bytewise
    lexicographic order. The result is limited to 2,147,483,647 entries.
    The supplied root is not included. Child names are
    joined with one `/` at the root boundary; other spelling in the supplied
    root is retained. A root symlink is opened normally, while symlinks found
    below the root are listed but not traversed. Open, read, metadata, close,
    size overflow, or allocation failures discard partial results and raise
    `walk_dir: unable to read <root>`. A same-named user function does not
    replace this builtin. It uses the host's POSIX directory APIs.

- ensure_dir(path: string) -> void
  - Recursively create missing directories in the path. Existing directories
    succeed unchanged, and a symlink to a directory is accepted. New
    directories use mode 0777 subject to the process umask. If a later path
    component fails, directories already created by the call remain. An empty
    path, a regular-file component, or another creation failure raises
    `ensure_dir: unable to create <path>`; the error can be caught with `try` /
    `catch`. This POSIX builtin takes precedence over a same-named user function.

- remove_path(path: string) -> void
  - Remove the path entry with POSIX `unlink`. A regular file or symbolic link
    is removed; a symbolic link's target is left alone. Directories and missing
    paths fail with `remove_path: unable to remove <path>`. The error is
    catchable, and this builtin takes precedence over a same-named user function.

- rename_path(source: string, destination: string) -> void
  - Rename a file, directory, or symbolic link with POSIX `rename`. Replacement
    of an existing destination follows the host's POSIX rules; cross-filesystem
    moves fail. Failures raise
    `rename_path: unable to rename <source> to <destination>`, which can be
    caught with `try` / `catch`. This builtin takes precedence over a same-named
    user function.

- With `import filesystem;`, `file_times(path)` and `path.file_times()` return
  a `FileTimes` record. One metadata query reads both timestamps for a file
  or directory, following symbolic links.
  - `modified_seconds` and `created_seconds` are integer seconds since the Unix
    epoch (UTC). Add the corresponding `modified_nanoseconds` or
    `created_nanoseconds` field (0 through 999,999,999) as a fractional second.
    Actual precision depends on the filesystem. Windows reports 100 ns units.
  - `has_creation_time` indicates whether a creation timestamp is available.
    If unavailable, both creation fields are zero. Linux uses `statx` birth
    time where available and falls back to modification time only on systems
    without `statx`. Inode change time is never used as creation time.
  - Missing paths, dangling links and other lookup failures raise the catchable
    error `file_times: unable to inspect <path>`.

  ```tb
  import filesystem;

  int main(string[] args):
      FileTimes times = args[1].file_times()
      print(times.has_creation_time ? times.created_seconds : times.modified_seconds)
      return 0
  ```

- path_exists(path: string) -> bool, is_file(path: string) -> bool, and
  is_dir(path: string) -> bool
  - Inspect the path at runtime using POSIX `stat`, following symbolic links.
    `path_exists` is true for any existing target; `is_file` is true only for
    regular files; `is_dir` is true only for directories. Missing paths and
    paths with a non-directory parent component return false. Other inspection
    errors raise a catchable `<function>: unable to inspect <path>` message.
    Same-named user functions do not replace these direct builtins.

- read_lines(path: string) -> string[]
  - Read lines in one pass and return them in a `string[]`, including from
    non-seekable inputs such as `/dev/stdin`. Each LF ends a line. The reader removes
    that LF and one CR immediately before it. It keeps blank lines, standalone
    CR characters and a final unterminated line. A final LF adds no extra line.
    Use `read_file(path).split_lines()` to retain the CR in CRLF input.
  - If reading stops before EOF, including when the line buffer cannot grow,
    or closing the file fails, the reader discards the partial array and
    raises `read_lines: unable to read <path>`.

- read_bytes(path: string) -> byte[]
  - Read a binary file into a new compact byte array. For an `int[]`
    result, use `path.read_bytes().to_ints()`.
    Empty files produce an empty array. NUL, LF and CRLF bytes are preserved.
    A failed open, read or close raises `read_bytes: unable to read <path>`.
- write_bytes(path: string, data: byte[]) -> void
- write_bytes(path: string, data: int[]) -> void
  - Replace the file with the exact bytes in `data`. An empty array creates
    or truncates the file. Values outside 0 through 255 raise
    `write_bytes: value outside 0..255 for <path>` before the file is opened.
    A failed open, write or close raises `write_bytes: unable to write <path>`.
    An I/O failure after opening can leave a partial file.
  - Both functions support method syntax. For example,
    `path.write_bytes([0, 13, 10, 255])` followed by `path.read_bytes()`
    returns `[0, 13, 10, 255]` on every platform.

- read_file(path: string) -> string
  - Read the file as one tb string in binary mode (`rb`). Like `write_all`
    and `append_all`, this preserves LF and CRLF exactly on every platform.
    These string APIs do not support embedded NUL bytes.
  - The reader reuses a private buffer across lines, normally doubling its
    capacity when needed. The returned string can retain unused capacity.
  - If reading stops before EOF, including when the line buffer cannot grow,
    or closing the file fails, the reader discards the partial text and
    raises `read_file: unable to read <path>`.

- split_lines(text: string) -> string[]
  - Split at each LF, preserving empty lines and any preceding CR. A final LF ends the last line. Empty input returns an empty array.

- write_all(path: string, text: string) -> void
  - The self-hosted compiler supports this helper. It overwrites or creates `path` at runtime, writing `text` exactly without adding a newline. Empty text creates or truncates the file to zero bytes.
  - The exact path `/dev/stderr` writes to inherited standard error, including when redirected to a file or pipe. It preserves existing output and leaves the stream open for subsequent writes.
  - Opening, writing, or closing failures raise `write_all: unable to write <path>`; an uncaught failure prints that message and exits with status 1.
  - It borrows both strings, accepts const string bindings, and supports UFCS as `path.write_all(text)`. A user-defined function named `write_all` takes precedence over the builtin.
  - For a small versioned save with a single writer, put a format name and
    version on the first line. Use one line per integer field. Write a
    temporary file alongside the save so a failed write leaves the previous
    save intact. A failed operation can leave the temporary file behind.

    ```tb
    void save_progress(string path, int wave, int stone):
        string[] fields = ['progress 2', wave.to_string(), stone.to_string()]
        string pending = path + '.tmp'
        pending.write_all(fields.join('\n'))
        rename_path(pending, path)
    ```

    On load, use `read_lines(path)` and check both the header and field count
    before indexing. For example, if version 1 stored only the wave, supply
    a default stone count for that version. Reject unknown versions. Convert
    fields with `to_int()` and check their ranges before replacing live state.
    This format requires escaping if text fields can contain newlines.

- append_all(path: string, text: string) -> void
  - Append `text` to `path` at runtime without adding a newline. Create the file when it does not exist. Empty text leaves existing contents unchanged and creates an empty file when needed.
  - Opening, writing, or closing failures raise `append_all: unable to write <path>`; an uncaught failure prints that message and exits with status 1.
  - It borrows both strings, accepts const string bindings, and supports UFCS as `path.append_all(text)`. A user-defined function named `append_all` takes precedence over the builtin.

- open(path: string) -> file
  - Open a file handle for binary writing (`wb`) at runtime. If opening fails, raise `open: unable to open <path>`; an uncaught failure prints that message and exits with status 1. Use `read_file` or `read_lines` for reads.

- write_line(f: file, line: string) -> void
  - Append `line` followed by one LF byte on every platform. A write failure raises the
    owned message `write_line failed`; if caught, the file remains open so the
    caller can close it.

- write_lines(f: file, lines: string[]) -> void
  - Append each string in `lines` followed by one LF byte. The first write failure raises
    `write_lines failed` and stops before writing further lines; if caught, the
    file remains open so the caller can close it.

- close(f: file) -> void
  - Close a file handle after writing. A flush or close failure raises the owned
    message `close failed`. A close attempt consumes the handle even on failure;
    do not use it again. Uncaught write and close failures print their message
    and exit with status 1.

Conversion and numeric helpers

- to_int(s: string) -> int
  - Parse a signed 64-bit ASCII base-10 integer. Optional ASCII whitespace (space,
    tab, line feed, carriage return, vertical tab, or form feed) may surround
    an optional sign and one or more ASCII digits. The entire trimmed string
    must be a valid integer and fit in the signed 64-bit range. Invalid, null, or
    out-of-range input raises `to_int: invalid integer`. If `s` is compile-time
    known, it may resolve at compile time. A declared function or record named
    `to_int` keeps precedence.
  - The same conversion is available as `s.to_int()` with no explicit arguments.

- to_num(s: string) -> num
  - Parse an ASCII decimal at runtime into a signed 64-bit coefficient and decimal scale, preserving fractional trailing zeroes. The input allows an optional `+` or `-`, digits, and at most one decimal point; at least one digit is required. Whitespace and exponents are not accepted. Invalid input, an out-of-range coefficient, or a scale above 2,147,483,647 raises `to_num: invalid number`. A declared function or record named `to_num` keeps precedence over the builtin.
  - The same conversion is available as `s.to_num()` with no explicit arguments.

- `to_hex(value)` and `to_oct(value)` convert an `int` to a string in base 16 or base 8. They also work as `value.to_hex()` and `value.to_oct()`. Results use lowercase digits, omit base prefixes, and put a minus sign before negative magnitudes. Zero returns `'0'`.
- to_string(value) -> string
  - Convert a scalar, record, collection, or resource handle to a string. The result is a snapshot, so later mutations do not change it.
  - A matching user-defined `to_string` for a record takes precedence in both direct and method calls. Printing and concatenation still use the built-in representation.
  - `to_string(n)` and `n.to_string()` accept `num` values and preserve their decimal scale, including trailing zeroes. Numeric UFCS forms `int_value.to_string()` and `num_value.to_string()` take no explicit arguments.

- popcount(value: int) -> int
  - Count the set bits in the 64-bit two's-complement representation of `value`.

- `n.floor()` and `n.ceil()` return an `int` from a `num`. Floor rounds
  toward negative infinity and ceil rounds toward positive infinity. For
  example, `(-3.8).floor()` is `-4` and `(-3.8).ceil()` is `-3`.
  The methods take no arguments and leave whole numbers unchanged.

- round(n: num, target_scale: int) -> num
  - Round `num` to `target_scale` using half-away-from-zero tie handling. The
    native backend performs the operation at runtime, including for literal
    inputs. A negative target scale rounds to that power of ten and returns a
    scale-zero `num`; for example, `round(123.45, -1)` is `120`. If that
    rounded integer does not fit the signed 64-bit `num` value, the runtime
    aborts. At target scale `-19`, magnitudes at or above the `5e18` tie can
    round to an unrepresentable `1e19` result and abort. Negative target scales
    of `-20` or less produce zero for the current representable `num` range.
- Integer overflow is currently unchecked; tb does not yet expose widened integer types beyond 64-bit `int`.

String helpers

Managed string allocation aborts if its requested length is invalid or storage cannot be allocated.

- `text.parse(pattern)` matches a whole string against a string literal.
  The compiler uses the fields in the pattern to determine the return type.
  One field returns a scalar. Multiple fields return a tuple in field order.

  ```tb
  string line = 'RRP is at -12,+34'
  const (name, x, y) = line.parse('{} is at {:int},{:int}')
  int id = 'id=42'.parse('id={:int}')
  ```

  - `{}` and `{:string}` capture text exactly, including whitespace or
    an empty string. `{:int}` uses the signed 64-bit rules of `to_int()`.
    Write `{{` or `}}` for a literal brace.
  - The prefix and suffix must match the beginning and end of the input.
    Each interior separator matches its first occurrence after the previous
    field starts. There is no backtracking. For example, `'a:b:c'.parse('{}:{}')`
    returns `('a', 'b:c')`.
  - A missing literal or overlapping prefix and suffix raises
    `parse: pattern mismatch`. Once the structure matches, an invalid or
    out-of-range integer raises `to_int: invalid integer`.
  - Patterns must contain at least one field. Adjacent fields without a
    literal separator, unmatched braces, unknown field types and nonliteral
    patterns are compile errors. A declared function named `parse` keeps
    precedence.

- With `import strings;`, these parsing helpers return new arrays. Empty
  input or no matches produce an empty array.
  - `text.ints()` extracts runs of ASCII digits in order. A `+` or `-`
    immediately before a run is its sign, so `'1-3'.ints()` yields
    `[1, -3]`. Use `split('-')` for unsigned range endpoints. Each run
    uses `to_int()` and raises `to_int: invalid integer` on signed 64-bit overflow.
  - `text.words()` splits on runs of spaces, tabs, LF and CR, omitting
    empty fields and keeping punctuation.
  - `text.split_blocks()` groups consecutive nonblank lines. It normalizes
    CRLF to LF, ignores leading, repeated and trailing blank lines, and
    preserves the text of nonblank lines, including indentation. A line
    is blank if trimming it leaves no text. Blocks have no trailing LF.

  ```tb
  import strings;

  int main():
      const (x, y) = 'Point(-3, +5)'.ints()
      print('one   two'.words())            # ['one', 'two']
      print('a\r\n\r\nb'.split_blocks())    # ['a', 'b']
      return 0
  ```

- split(s: string, sep: string) -> string[]
  - Split string on `sep`. Also available as UFCS: `s.split(',')`. A string separator that produces more than 2,147,483,647 fields causes the native runtime to abort before allocating the result array.
  - A matching declared function named `split` keeps direct-call precedence;
    untyped array arguments receive the matching parameter types.
  - UFCS helpers can be used in assignments too, for example `parts = text.split(',');` and `text = text.trim();`.
  - With `import regex;`, `split(s, pattern)` and `s.split(pattern)` also accept a compiled `Regex`. They preserve empty fields and use the match priority described below. Each capturing group contributes its captured text after the field before that match, in opening-parenthesis order; a group that did not participate contributes an empty string.
  - `text.regex_split_n(pattern, max_splits)` uses the same regex splitting rules and stops after at most `max_splits` delimiter matches. Capture fields do not count toward the limit, and the final field contains the unsplit remainder. Zero returns the entire input as one field. A negative limit raises `regex_split_n: negative split limit`.
    Empty-match progress follows the rule below. An invalid regex acts as no separator and returns one field containing `s`. Splitting with capture groups uses the same repeat-nesting limit as the regex capture APIs.

- trim(s: string) -> string
  - Remove leading and trailing whitespace. UFCS sugar `s.trim()` supported.

- trim_left(s: string) -> string
  - Remove leading whitespace only. UFCS sugar `s.trim_left()` supported.

- trim_right(s: string) -> string
  - Remove trailing whitespace only. UFCS sugar `s.trim_right()` supported.

- substring(s: string, start: int) -> string
  - Return the substring from `start` to the end.

- substring(s: string, start: int, end: int) -> string
  - Return the substring from `start` up to `end` (exclusive).

- char_at(s: string, index: int) -> string
  - Return the single-character string at `index`. `s[index]`, `s.char_at(index)`, and `s[index:index+1]` are equivalent practical options.

- index_of(s: string, sub: string) -> int
  - Returns the UTF-8 character position of the first matching byte sequence, counting non-continuation bytes before the match, or `-1`. This position can differ from the byte offsets used by string indexing, `substring`, and regex search.

- With `import strings;`, `text.to_array()` returns a new mutable `string[]` containing the elements of string iteration in order. An empty string returns an empty array.

- `import strings;` provides `byte_index_of(text, needle) -> int` and `byte_index_of_from(text, needle, start) -> int`, including UFCS calls. These search for the first exact byte sequence and return a byte offset usable with indexing, `substring`, and regex positions. The `start` form searches at or after a byte offset; a negative start or a start beyond the text length returns `-1`. An empty needle matches any valid start, including the end. The search may begin inside a multibyte UTF-8 sequence and takes O(text length × needle length) time. The module is embedded; `strings` is a reserved built-in module name and takes precedence over a same-named local module.
- `byte_last_index_of(text, needle) -> int` from `strings` searches backward for an exact byte sequence. It returns the last matching byte offset, including overlapping matches, or `-1` if there is no match. An empty needle returns the text length. The UFCS form is `text.byte_last_index_of(needle)`.
- `byte_last_index_of_before(text, needle, end)` searches the prefix ending at the exclusive byte offset `end`. The entire match must fit in that prefix. An empty needle returns `end`. An offset outside `0..text.length()` or a missing match returns `-1`. The UFCS form is `text.byte_last_index_of_before(needle, end)`.
- `byte_count(text, needle) -> int` counts non-overlapping occurrences of an exact byte sequence, including via `text.byte_count(needle)`. An empty needle matches every byte boundary, giving the byte length plus one; an empty text therefore has one empty match. UTF-8 is treated as bytes, consistent with the module's byte-offset searches.
- `byte_count_from(text, needle, start) -> int` counts non-overlapping matches at or after a byte offset, including `text.byte_count_from(needle, start)`. Invalid starts return zero. For an empty needle, every byte boundary from `start` through the end matches.
- `text.byte_find_all(needle)` returns the ascending byte offsets of non-overlapping exact matches. `text.byte_find_all_from(needle, start)` begins at the given byte offset. An empty needle matches every byte boundary through the end. Invalid starts and missing matches return an empty array.
- `byte_partition(text, needle) -> string[]` returns the prefix, the first exact byte match, and the suffix. A missing match returns `[text, "", ""]`. An empty needle matches at byte zero and returns `["", "", text]`. The UFCS form is `text.byte_partition(needle)`.
- `byte_rpartition(text, needle) -> string[]` returns the prefix, the last exact byte match, and the suffix. A missing match returns `["", "", text]`. An empty needle matches at the end and returns `[text, "", ""]`. The UFCS form is `text.byte_rpartition(needle)`.
- `byte_split_n(text, separator, max_splits) -> string[]` splits on at most `max_splits` exact byte matches and returns the remaining text as the final field. It preserves empty fields. Zero splits returns the entire text as one field. An empty separator or a negative limit raises an exception. The UFCS form is `text.byte_split_n(separator, max_splits)`.
- `text.byte_rsplit_n(separator, max_splits)` splits at up to that many exact, non-overlapping byte matches from the right. The fields stay in their original order, including empty fields. The first field holds the unsplit prefix. An empty separator or negative limit raises an exception.
- `text.byte_replace_n(needle, replacement, max_replacements)` replaces up to that many non-overlapping exact byte matches from the left. Replacement text is inserted literally. Zero leaves the text as-is. An empty needle or negative limit raises an exception.
- `text.byte_rreplace_n(needle, replacement, max_replacements)` uses the same literal replacement rules and selects non-overlapping matches from the right. For example, `'a:b:c'.byte_rreplace_n(':', '/', 1)` returns `'a:b/c'`.

- contains(s: string, sub: string) -> bool
  - True when `sub` appears in `s`.

- is_digit(ch: string) -> bool
  - True when `ch` is a single ASCII digit.

- is_alpha(ch: string) -> bool
  - True when `ch` is a single ASCII letter.

- is_alnum(ch: string) -> bool
  - True when `ch` is a single ASCII letter or digit.

- is_whitespace(ch: string) -> bool
  - True when `ch` is a single whitespace character.

- is_space(ch: string) -> bool
  - Alias for `is_whitespace(ch)`.

- last(s: string) -> string
  - Return the last byte-character as a single-character string, or `''` for the empty string. Both `last(s)` and `s.last()` are supported for runtime and const strings; Unicode codepoint handling is not provided. A matching same-name user function or lowercase `last` record constructor takes precedence; a mismatched declaration does not block the builtin.

- replace(s: string, old: string, new: string) -> string
  - Replace non-overlapping occurrences of `old` from left to right. An empty `old` leaves the text unchanged.

- join(arr: string[], sep: string) -> string
  - Join array elements with `sep`. Both `join(parts, sep)` and `parts.join(sep)` are supported.
  - A matching user-defined function keeps direct-call precedence. Its declared
    native array parameter types provide context for empty array arguments,
    including nested empty rows; other arguments must match its signature.

Array helpers

- length(x: T[] | string | map) -> int
  - Return length of an array, string, set, or map. Direct `length(value)` and UFCS `value.length()` support strings, native arrays, sets, maps, and arrays of declared record types.
  - A recognized owned record-array expression used only by either query is released after the length is read; named bindings (including const bindings), borrowed, global, record-field, moved, or reused receivers remain with their owners.

- push(arr: T[], value: T) -> int
  - Append `value` and return the new array length. Direct calls `push(values, item)` are supported for native `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]`, and for arrays of declared record types, including zero-field records. The item type must match the array element type, including `int[]` rows for `int[][]`, `bool[]` rows for `bool[][]`, and `string[]` rows for `string[][]`. Array methods such as `values.push(item)` keep their existing support for these families and record arrays.
  - Nested `int[][]`, `bool[][]`, and `string[][]` methods accept typed empty rows, for example `int[][] rows = []; rows.push([1, 2]);` or `string[][] rows = []; string[] row = []; rows.push(row);`. Pushing a borrowed row stores an independent row snapshot; an owned row literal or call result transfers into the outer array.
  - Direct nested pushes accept typed empty rows, preserve borrowed rows as independent snapshots, and transfer owned row literals or call results. A direct call uses a declared user function or lowercase `push` record constructor before the native builtin. For native `int[]`, `bool[]`, and `string[]` receivers, the UFCS method uses the native builtin ahead of a same-named user function. Record-array pushes snapshot borrowed record items and transfer owned record items. A recognized sole-use owned temporary used as the receiver of a direct or UFCS builtin is released after the new length is read for `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]`, and for record arrays; named, borrowed, global, record-field, moved, or reused arrays remain with their owners. Borrowed strings are retained before growth, and owned string values transfer into the array.

- pop(arr: T[]) -> T
  - For `Record[]`, `values.pop()` removes and returns the last record. An empty array aborts because there is no default record. For `Record[][]`, `rows.pop()` removes the last row or returns a fresh empty row if the grid is empty. Owned values transfer to the caller and borrowed values are copied. The direct form `pop(values)` works the same way. Both forms require a mutable receiver.
  - Remove and return the last element. For `bool[]`, `pop(flags)` and `flags.pop()` return the last boolean and reduce the array length by one. Popping an empty `bool[]` returns `false` and leaves it empty. For `string[]`, both forms return the last string; popping an empty array returns an empty string. The popped value remains valid after the array is cleared or reused. A sole-use owned inline `bool[]` or `string[]` receiver is released after `pop()` returns; named and reused receivers remain available to their owners. A user-defined function named `pop` takes precedence for direct and UFCS calls. A lowercase `pop` record constructor takes precedence for `pop(words)` while `words.pop()` still invokes the builtin.
  - For `int[]`, `pop(values)` and `values.pop()` remove and return the last integer. Popping an empty array returns `0` and leaves it empty. An owned inline receiver used only by `pop()` is released after the integer result is read; named and reused receivers remain available to their owners. A user-defined function or lowercase `pop` record constructor keeps precedence for direct calls; `values.pop()` keeps its native array-method precedence.
  - For `int[][]`, `bool[][]`, and `string[][]`, `pop(rows)` and `rows.pop()` remove and return the last mutable row. An owned row transfers to the caller; a borrowed row is copied before removal. Popping an empty outer array returns a new typed empty row and leaves the outer array empty. The returned row remains usable after the array is destroyed. A lowercase `pop` record remains a direct-call constructor, while `rows.pop()` invokes the array method. Results from nested-array `pop()` are owned: storing, returning, inserting, or passing them to a normal tb function transfers or releases the row through the usual array ownership rules. A popped row used only by a scalar query such as `rows.pop().sum()`, `rows.pop().length()`, or `rows.pop().is_empty()` is released after that query. An inline owned `bool[]`, `string[]`, `int[]`, `int[][]`, `bool[][]`, or `string[][]` receiver used only by `pop()` is released after the element has been detached; named and reused receivers remain available to their owners.

- last(arr: T[]) -> T
  - For `Record[]` and `Record[][]`, `values.last()` and `last(values)` return an independent deep copy of the last record or row, including its managed fields. A const receiver is allowed. An empty receiver aborts. A grid whose last row is empty returns an empty row.
  - For native `int[]` and `bool[]`, return the last element without changing the array. For `string[]`, return an independent string copy of the last element without changing the array; the copy remains valid after the source slot is popped or the array is cleared or destroyed. Also available as `arr.last()`, including for const arrays. Calling either form on an empty array aborts before reading an element.
  - For `int[][]`, `bool[][]`, and `string[][]`, return an independent mutable copy of the last row. The outer array is unchanged, and an empty selected row is valid. Calling either form on an empty outer array aborts before reading an element; immutable strings in a copied `string[]` row may be shared.
  - A recognized owned native-array temporary used only as the direct or UFCS receiver is released after `last` has produced its result. Named or reused arrays remain available, and string receivers keep their existing lifetime behavior.
  - A matching same-name user function or lowercase `last` record constructor takes precedence; a different parameter signature does not block the builtin. Record constructors can be called directly or through UFCS.

- insert(arr: T[], index: int, value: T) -> int for `int[]`, void for other supported arrays
  - For packed `byte[]`, use `data.insert(index, value)` or `insert(data, index, value)` with an `int` index and a `byte` value. Negative indices insert at the front and indices beyond the end append. For example, `data.insert(0, 255.to_byte())` prepends one byte.
  - For record arrays and grids (`Record[]`, `Record[][]`, `int[][]`, `bool[][]`, and `string[][]`), use `values.insert(index, value)` or `insert(values, index, value)` as a statement. A grid takes a whole row of the matching type, including `[]`. Negative indices insert at the front and indices beyond the end append. Borrowed records and rows are copied before shifting, so `rows.insert(0, rows[1])` creates an independent row. Owned temporaries transfer into the array. A user function named `insert` takes precedence in both forms.
  - Both direct calls (`insert(values, index, value)`) and array methods (`values.insert(index, value)`) are supported for native `int[]`, `bool[]`, and `string[]`. Insertion shifts the selected element and later values right. The full signed 64-bit index is used: negative indices clamp to the start, and indices past the end append. Inserting at the last occupied index preserves that element in the new final slot. The index must be `int`, and the value must match the array element type. `int[]` insertion returns the new array length; `bool[]` and `string[]` insertion return `void` and must be used as statements. Borrowed strings are retained before mutation; owned string temporaries transfer into the array. A direct user-defined `insert` function or a record named `insert` keeps precedence over the builtin. For UFCS, `int[]` uses the builtin ahead of a same-named user function; `bool[]` and `string[]` preserve user-function precedence. A recognized sole-use owned array temporary passed to the direct builtin call or used as the receiver of a builtin UFCS method call is released after insertion. Named, borrowed, global, record-field, or reused arrays remain with their owners.

- remove_at(arr: T[], index: int) -> T
  - For native arrays, both `remove_at(arr, index)` and `arr.remove_at(index)` remove the selected value, shift later values left, and return it. The index must be an `int`; the full signed 64-bit value is used. Negative and past-end indices return `0` for `int[]` or `byte[]`, or `false` for `bool[]` without changing the array.
  - A recognized owned `int[]` or `bool[]` temporary used only as the direct or UFCS receiver is released after the scalar result is read; named, borrowed, global, record-field, or reused arrays remain with their owners. Empty arrays and invalid indices keep their existing default results.
  - A direct user-defined `remove_at` function takes precedence over the builtin; a record named `remove_at` remains a direct-call constructor. For UFCS, `int[]` uses the builtin ahead of a same-named function, while `bool[]` and `string[]` preserve user-function precedence.
  - For `string[]`, removal returns the selected string. The index must be an `int`; negative and out-of-range indices, including on an empty array, return an owned empty string without changing the array. The returned string remains valid after the source is cleared or reused. Owned slots transfer their string; borrowed slots return an independent copy. A recognized owned array temporary used only as the direct or UFCS receiver is released after the string has been detached, including on invalid or empty calls. Named, borrowed, global, record-field, or reused arrays remain with their owners.
  - For `int[][]`, `bool[][]`, `string[][]`, and record grids, `rows.remove_at(index)`
    and `remove_at(rows, index)` remove one row and shift later rows left.
    Negative indices count from the end. An out-of-range index fails the
    bounds check, including on an empty grid. The caller takes ownership of
    the removed row, copying it first if borrowed. The result remains valid
    after clearing or reusing the grid.
  - For declared record arrays, `remove_at(items, index)` and `items.remove_at(index)` remove and return the selected record, shifting later elements left. The result owns the removed record. Negative indices count from the end, and an out-of-range index fails the bounds check.

- fill(arr, value) -> void for matching pairs: `byte[]`/`byte`, `int[]`/`int`, `bool[]`/`bool`, `string[]`/`string`, `int[][]`/`int[]`, `bool[][]`/`bool[]`, `string[][]`/`string[]`, `Record[]`/`Record`, or `Record[][]`/`Record[]`.
  - Replace every existing element with `value`, preserving length. The value type must match the array element type. Also available as `arr.fill(value)`. When a declared user function named `fill` is selected, its typed array parameters provide context for bare empty literals in direct and UFCS calls, including the receiver. Same-named record declarations remain excluded from UFCS empty-literal context.

- copy(arr: int[] | bool[] | string[] | int[][] | bool[][] | string[][]) -> same array type
  - Return an independent mutable snapshot. Also available as `arr.copy()`.
  - Nested arrays copy their rows as well as the outer array; immutable strings may be shared. When a declared user function named `copy` is selected, its typed array parameters provide context for bare empty literals in direct and UFCS calls, including the receiver. Same-named record declarations remain excluded from UFCS empty-literal context.

- clear(arr: T[]) -> void
  - For `string[]`, clear releases owned strings in live slots and keeps the array storage available for reuse. For `bool[]`, it releases the element buffer and resets the length to zero. The array can be filled again with `push` or `insert`. Both `clear(arr)` and `arr.clear()` support all native array types, including record arrays and grids.
  - For mutable record arrays, `items.clear()` and `clear(items)` release owned records and leave borrowed records valid. The length becomes zero and the array retains its capacity for later pushes. A user-defined `clear` function takes precedence in both forms.
  - For `bool[][]`, clear releases owned rows and outer slot storage and resets the length to zero. Borrowed rows remain valid.
  - For `int[][]` and `string[][]`, clear releases owned live rows, preserves borrowed rows, clears the outer slots, and sets the outer length to zero while keeping its storage available for reuse. Also available as `rows.clear()`. A user-defined `clear` function takes precedence for direct and UFCS calls; a lowercase `clear` record remains a direct-call constructor while `rows.clear()` uses the builtin.

- contains(arr: T[], value: T) -> bool
  - Return `true` when the array contains `value`. Search supports `int[]`, `bool[]`, `string[]`, `Record[]`, and grids of those types. Also available via UFCS (`arr.contains(value)`) and membership syntax (`value in arr`). Queries borrow the array and item, preserve the array contents and length, and require the item type to match the array element type.

- index_of(arr: T[], value: T) -> int
  - For the same arrays and grids as `contains`, return the first matching zero-based index or `-1` when no item matches. Also available via UFCS (`arr.index_of(value)`). String items compare by content. Queries borrow the array and item, preserve the array contents and length, and require the item type to match the array element type.
  - `contains`, `index_of`, `in`, and `not in` compare rows by length and element order. For example, if `int[][] rows = [[1, 2], [], [1, 2]]`, then `rows.index_of([1, 2])` returns `0`, `rows.contains([2, 1])` is false, and `[] in rows` is true.
  - Records must have the same declared type and only `int`, `bool`, or `string` fields. All fields must match, with strings compared by content. This rule also applies to rows of records. These search operations do not change which types support the `==` operator.

- is_empty(x: string | T[] | set<T> | map<K, V> | prio_q<T>) -> bool
  - Return `true` when the value has no items. UFCS sugar such as `arr.is_empty()` and `scores.is_empty()` is supported.
  - Direct calls also support native sets, maps, and priority queues, including `set<Record>` and `prio_q<Record>`.
  - For scalar strings, `is_empty(value)`, `value.is_empty()`, and `value.length()` release a recognized owned string temporary when it is used only by that query. Named, borrowed, const, global, field, moved, and reused strings remain with their owners.
  - For native `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]`, array `length` and `is_empty` queries borrow their receiver. A recognized owned array expression used only for the query is released after the result is computed; a named array remains available for later use.
  - Direct calls and UFCS queries support `is_empty` for native `int[]`, `bool[]`, `string[]`, `int[][]`, `bool[][]`, and `string[][]`. Nested-array queries test whether the outer array has rows: `[[]]` is not empty. The query does not change the receiver's length or contents; named, borrowed, const, global, record-field, moved, or reused arrays stay with their owners.
  - A direct `is_empty(values)` call uses the native built-in for `int[]` and `string[]`, as before. For `bool[]`, `int[][]`, `bool[][]`, and `string[][]`, a same-named user function or lowercase record constructor keeps normal direct-call precedence.
  - For arrays of declared record types, both `is_empty(records)` and `records.is_empty()` return `bool` and borrow their receiver. A recognized owned record-array expression used only by the query is released after the boolean result is computed; named bindings (including const bindings), borrowed, global, record-field, moved, or reused receivers remain with their owners.

- `values.reverse()` and `reverse(values)` reverse an array in place and return `void`. Both support
  `int[]`, `bool[]`, `string[]`, their two-dimensional forms, and declared
  record arrays. For two-dimensional arrays, it reverses the order of the rows.
  Empty and single-element arrays keep their order.
- `print(records)` displays records with their field names in declaration order. Fields use the same formatting recursively, including arrays and other records. For example, an array containing `Entry('x', 2)` prints `[Entry(key='x', value=2)]`.
- `items.distinct()` returns an independent array of the first occurrence of
  each value, in input order. It accepts `int[]`, `num[]`, `bool[]` and
  `string[]`, including const arrays. Records with supported map-key fields
  also work. For records, all fields participate in equality and the first
  matching record is copied into the result. Strings compare case-sensitively.
  Decimals compare by numeric value and retain the first occurrence's scale.
  For example, `[2.50, 2.5, 0.0].distinct()` returns `[2.50, 0.0]`.
  Empty inputs produce empty arrays.
- `distinct`, `frequencies`, `group_by`, `sort_by`, `min_by` and `max_by` also
  accept the array as the first argument in a direct call. For example,
  `group_by(ids, n -> n % 2)` is equivalent to `ids.group_by(n -> n % 2)`.
- The following methods return new collections and leave
  the input unchanged. Empty inputs produce empty results. Keys use ordinary
  map equality.
  - `items.frequencies()` returns a map from each item to its occurrence count.
    The input may contain integers, strings, booleans, decimals or records
    suitable for map keys. For example, `[true, false, true].frequencies()`
    returns a `map<bool, int>` with counts 2 and 1.
  - `items.group_by(f)` also accepts `bool[]`, `num[]` and one-dimensional arrays
    of declared records. For example, `prices.group_by(x -> x.floor())`
    returns a `map<int, num[]>` and preserves each decimal's scale.
    For boolean input, `flags.group_by(x -> x ? 1 : 0)`
    returns a `map<int, bool[]>` with independent buckets for the values present.
    For example, `items.group_by(x -> x.id)` returns a `map<int, Item[]>` for
    an `Item[]` with integer IDs. Each bucket holds independent copies of its
    records, so clearing the source leaves the groups intact.
    The method calls a named function or noncapturing expression
    lambda once per item in input order. The key must be an `int` or `string`.
    Each key maps to an array of matching items in input order, including duplicates.
  - Both maps use normal map iteration order. String keys follow first occurrence.
    Integer keys follow `int_keys()` table order, which can change as a map grows.

  ```tb
  int[] ids = [3, 1, 3, 2]
  var counts = ids.frequencies().entries()
  print(ids.distinct())                # [3, 1, 2]
  var groups = ids.group_by(n -> n % 2)
  print(groups[1])                     # [3, 1, 3]
  ```
- `values.sort()` and `values.sort(compare)` sort in place and return a
  borrowed reference to the array. The built-in operation is method-only.
  - Without a comparator, integers sort in ascending signed order, booleans
    put `false` first, and strings use ascending bytewise lexicographic order.
  - Every native array accepts a named comparator `int compare(T a, T b)`.
    A negative result puts `a` first, a positive result puts `b` first, and
    zero means equal. Records and rows require an explicit comparator because
    they have no default ordering. A grid comparator receives two rows and
    changes the order of whole rows. For example, to put shorter rows first,

    ```tb
    int shorter(int[] a, int[] b):
        return a.length() - b.length()

    int main():
        int[][] rows = [[1, 2], [], [3]]
        rows.sort(shorter)
        print(rows)
        return 0
    ```

  - Record arrays also accept inline integer-field comparators such as `(Item left, Item right) -> left.key - right.key` for ascending order and `(Item left, Item right) -> right.key - left.key` for descending order when `key` is a declared `int` field. The backend compares signed field values using their declared record offsets; this form sorts in place and the result borrows the source array. Both comparator parameters must match the declared record element type. A mismatched parameter or a missing or non-`int` field produces a compiler diagnostic before LLVM emission.
  - Invalid named comparators for those native array sort methods produce a compiler diagnostic. Scalar functions named `sort` keep normal method-call dispatch, for example `value.sort()` can call `int sort(int value)`.

- `values.sort_by(f)`, `values.min_by(f)` and `values.max_by(f)` select an
  `int`, `num`, `bool` or `string` key with a named function or a noncapturing
  expression lambda. Boolean keys order `false` before `true`. For example,
  `tasks.max_by(t -> t.urgent)` returns the first urgent task, or the first
  task if none are urgent. Other keys use ordinary `<` and `>` comparisons.
  - `sort_by` sorts in place by ascending key and borrows the array like
    `sort`. An empty array stays empty. Equal keys have no guaranteed
    relative order. The sort can evaluate a key multiple times, so use a
    deterministic selector without side effects or exceptions.
  - `min_by` and `max_by` return the first element with the smallest or
    largest key. They evaluate the selector once per element in input order
    without rearranging the array. Empty arrays raise `min_by: empty array`
    or `max_by: empty array`.

  ```tb
  int[] ids = [2, 1, 2]
  var entries = ids.frequencies().entries()
  entries.sort_by(e -> -e.value)
  print(entries[0].key)              # 2
  print(entries.min_by(e -> e.value).key)  # 1
  ```

- Inline callbacks on `map`, `filter`, `flat_map`, `sort`, `reduce`, and `create_prio_q` can omit parameter types when the receiver's array element type is known. For example, `entries.map(e -> e.key)` projects a record field, `entries.sort((a, b) -> b.value - a.value)` sorts by descending value, and `ids.reduce(a, b -> a * b)` multiplies integers. A typed empty array provides an element type. A bare `[]` does not.
- Decimal arrays preserve each element's scale. For example, `num[] prices = [1.50, 2.0]` prints as `[1.50, 2.0]` and `prices.contains(1.5)` returns `true`. Equality and searches compare numeric values.
  - Use `num` elements for literals, indexed writes, `push`, `insert` and `fill`. Arrays support iteration, slices, `copy`, `length`, `is_empty`, `last`, `pop`, `remove_at`, `index_of`, `in`, `extend`, `+=`, `clear` and `reverse`.
  - `prices.sort()` orders values numerically in place and returns the sorted array. For example, `prices.copy().sort().last()` gets the largest price from a nonempty array without changing the original. A named comparator can take two `num` arguments and return an `int`.
  - `prices.sum()` and `prices.product()` use fixed-point arithmetic and return `num`. Empty arrays return `0` and `1` respectively.
- `values.product()` or `product(values)` multiplies the elements of an `int[]` and returns an `int`. An empty array returns `1`. Multiplication follows the ordinary `int` overflow behavior.
- Direct calls to `reduce` and `sort` also accept inline two-parameter callbacks.
  For example, `reduce(values, a, b -> a + b)` folds the array and
  `sort(values, (a, b) -> b - a)` sorts integers in place in descending order.
- `values.reduce(acc, item -> expression)` folds a one-dimensional array
  of scalars or records from left to right. A named function works in
  either form, such as `items.reduce(larger)` or `reduce(items, larger)`
  for a function `Item larger(Item a, Item b)`. Both parameters and the expression result must have the element type. For example, on a `num[]` use `prices.reduce(a, b -> a + b)` or declare both parameters as `num`. The first element initializes the accumulator. A singleton returns its element without calling the lambda, and an empty array raises `reduce: empty array`. For example, `values.reduce(int a, int b -> a * b)` multiplies integers and `words.reduce(a, b -> a + '/' + b)` joins nonempty lists of strings.

- On a two-dimensional array, `map`, `filter` and `flat_map` pass one row
  at a time to the callback. For example, `grid.map(row -> row.length())`
  returns the row lengths, `grid.filter(row -> !row.is_empty())` copies
  the nonempty rows, and `grid.flat_map(row -> row)` flattens the grid
  in row order. Use either a named function or a lambda.
- `map`, `filter` and `flat_map` accept the array as the first argument in
  direct calls. For example, `map(filter(values, x -> x > 0), x -> x * 2)`
  is equivalent to `values.filter(x -> x > 0).map(x -> x * 2)`. The same
  callback restrictions apply to both forms.
- map(arr: T[], item -> expr) -> U[]
  - Apply a unary callback to each element in order and return a new array.
  - On `int[]` and `string[]`, a named function accepting the element type
    can return either `int` or `string`. For example, given `int size(string s)`,
    both `words.map(size)` and `map(words, size)` return an `int[]`.
  - For `int[]` and `string[]`, a named function, expression lambda or brace
    block returning `bool` produces a new `bool[]`, and one returning `num`
    produces a new `num[]`. For example, `values.map(x -> x > limit)`
    returns one flag per item, including false results.
    `lines.map(s -> s.to_num())` preserves the decimal scale of each input.
    Both forms can capture scalar values. All returning paths in a block
    must return the same type.
  - Arrays of `int`, `string`, `num` and `bool` can map to declared records
    with an expression lambda, named function or brace block. A record-returning
    block can capture scalar values. Each path must return the same declared
    record type or throw. For example,
    `words.map(w -> Item(w, w.length()))` builds an `Item[]` in input order.
    If `parse_point` accepts a string and returns a `Point`, both
    `lines.map(parse_point)` and `map(lines, parse_point)` produce a `Point[]`.
  - For `num[]`, use an expression lambda such as `prices.filter(p -> p > minimum).map(p -> p + fee)`. The parameter can be inferred or declared as `num`. A filter requires a boolean result and keeps the original values and decimal scales. A map can produce `num[]`, `int[]`, `bool[]`, `string[]` or a record array. For example, `prices.map(p -> p.floor())` produces integers. Both methods read scalar captures, visit elements in order and return independent arrays. Empty input skips the callback.
  - A decimal array also accepts a named function, as in `prices.filter(positive).map(twice)`. Each function takes one `num` or `const num` parameter. A filter must return `bool`. A map returns an array of the function's scalar or record result type. Use a unique function name for each callback.
  - Decimal `map` and `filter` also accept brace blocks with local declarations, assignments, `if`, `return` and `throw`. Blocks can use `while`, C-style `for` and `for (int i : range(n))` loops with `break` and `continue`. A return inside a loop ends the current callback. Provide a fallback return or throw because a loop can run zero times. Each path must return a value or throw, and all value returns must agree on one scalar type. A filter must return `bool`. Changing the parameter affects only that invocation. Captures are read-only.

    ```tb
    num[] adjusted = prices.map(p -> {
        if (p < 0.0) {
            return 0.0
        }
        return p + fee
    })
    ```
  - One-dimensional record arrays accept named callbacks, expressions and
    brace blocks returning `int`, `num`, `string`, `bool` or a declared record.
    For example, `items.map(x -> Label(x.name))` builds a `Label[]`, while
    `items.map(x -> x)` copies the records in input order. Lambdas can
    capture scalar values, as in `items.map(x -> x.count >= minimum)`.
    A callback can also project a field directly. For example, `entries[0:3].map(Entry<int, int> e -> e.key).sum()` sums the keys in the slice. The projected array is independent and preserves element order.
  - For `string[]` maps producing `int[]` or `string[]`, a typed `string` parameter may return an integer or string expression using its item, string literals, ordinary string operators and methods, direct calls to declared helpers with matching types, and read-only captures of visible `int`, `bool`, `string`, `int[]`, `bool[]`, and `string[]` bindings inside function bodies. Each captured array is an independent snapshot taken after the receiver and capture expressions are evaluated and before traversal; callbacks may index it and pass it to a matching array helper. A helper with a mutable array parameter can change that private snapshot for later callback invocations; the caller's array remains unchanged. Top-level global initializers cannot use captures. For example, `int[] ids = read_lines(path).map(string line -> line.to_int())` converts each line in order and raises the usual `to_int` exception on invalid input. The result is an independent `int[]` or `string[]`, according to the callback result type; empty input skips the callback, and a callback exception releases captured arrays, the partial result, and any owned temporary source before it is rethrown. Borrowed receivers stay available. Brace blocks may use initialized `int`/`bool` locals, scalar control flow, string comparisons, indexing, concatenation, `length()`/`is_empty()` queries, and compatible declared helper calls. Every returning path must produce the same type (`string` or `int`), and a block may also throw. The item and captured bindings are read-only; local names must be unique. Other string methods in blocks, other managed array captures, and managed locals remain unsupported.
  - For `int[]` maps producing `int[]`, the scalar-expression form lets an `int` parameter use integer and boolean literals, that parameter, integer arithmetic/bitwise/shift operators, comparisons, boolean logic, unary `-`, `!`/`not`, nested conditional expressions, and direct calls to declared top-level helpers. Nested, forward-declared, and cached helpers are supported with exact arity and type checks. Helpers run as part of the per-item expression, may read or mutate ordinary program state, and may throw. Boolean operators and conditionals retain lazy evaluation. The expression can also read in-scope `int`, `bool`, and `string` bindings, including const bindings, parameters, and uniquely declared globals. Captured strings support `length()` and `is_empty()` queries and can be passed to declared helpers. Capture values are evaluated after the receiver and before traversal; the nearest visible binding is used, and the lambda parameter shadows an outer binding of the same name. The complete expression must return `int`. For example, `values.map(int item -> item * (item + 1))`, `values.map(int item -> enabled ? scale(item, factor) : item)`, and `values.map(int item -> adjust(adjust(item, 1), offset))` build independent arrays without a manual push loop. Empty arrays do not evaluate the expression or call its helpers. Integer division/remainder and shifts keep their checked runtime behavior. Existing scalar-right-operand forms still evaluate an independent `int` operand once before traversal, and the existing exact same-item and specialized map forms keep their behavior. String captures and string helper parameters are supported. Managed captures, helper results, and locals are described below. Brace blocks are also accepted for native `int[]` callbacks. Their expressions use the scalar callback vocabulary above, plus string `length()`/`is_empty()` queries and string arguments to declared helpers. Blocks may use initialized scalar and managed locals, assignments, the scalar control-flow rules described for submitted workers, and declared helper calls in expressions. For `map`, all returning paths must agree on the result type. For `filter`, every return must be `bool`. Each block needs at least one value return and may throw. Loops and switches need a fallback return or throw. Local names are unique across the block, including the parameter and captures. The callback parameter is mutable for each item; captures are read-only snapshots. Top-level global initializers may capture uniquely declared global `int` and `bool` bindings using the same receiver-first snapshot rules; other capture types remain unsupported. Runtime initializers retain their existing declaration-order evaluation and ordinary global initialization rules; callback-side global mutations do not change that callback’s captured values. Existing legacy scalar-right-operand global maps remain available.

  - For native `int[]`, a scalar-expression `map` callback may also return
  `string`, producing an independent owned `string[]`. The callback may use
  string literals, string/integer concatenation, string-valued conditional
  expressions, matching declared helpers returning `string`, and the same
  captures and snapshot rules as integer-result callbacks. Brace-block callbacks
  may also return `string` on every returning path, using the block's supported
  string expressions, captures, and scalar locals. For example,
  `values.map(int item -> 'value=' + item)` formats each integer. Empty input
  skips the callback. If a callback throws, the partial result and captured
  arrays are released before the exception is rethrown. Top-level global
  initializers retain their existing `int`/`bool` capture limit.

  - For `bool[]`, use a named function, expression lambda or brace block
    returning `bool`, `int`, `num`, `string` or a declared record. The parameter can be inferred
    or declared as `bool` or `const bool`. Lambdas can capture scalar values.
    For example, `flags.map(x -> !x)` inverts each flag and
    `flags.map(x -> x ? 1.50 : 0.25)` produces a new `num[]`.
    The callback runs once per input element in order. Empty input skips
    the callback. If it throws, the partial result is released.

- filter(arr: T[], item -> bool) -> T[]
  - For `string[]`, a named predicate takes one string and returns a bool.
    Given `bool keep(string line)`, both `lines.filter(keep)` and
    `filter(lines, keep)` return a new array of matching strings in input
    order, including duplicates. Empty input skips the predicate.
  - One-dimensional arrays of declared records accept a named predicate,
    expression lambda or brace block returning `bool`. For example,
    `items.filter(x -> x.score >= minimum)` copies matching records into a
    new array in input order. Clearing the source leaves the result intact.
  - For `bool[]`, use an expression, a brace block or a named function
    taking a `bool` and returning a `bool`. Lambdas can capture visible
    scalar values. For example, `flags.filter(x -> !x)` keeps every false
    element in a new array. An empty input skips the predicate.
  - Keep the items for which the predicate returns `true` and return a new array.
  - For native `string[]`, a typed `string` parameter may return a boolean expression using that item, string, integer, and boolean literals, existing string methods/operators, comparisons, boolean operators, and direct calls to declared helpers with matching types. In a function body, the expression may capture visible `int`, `bool`, `string`, `int[]`, `bool[]`, and `string[]` bindings as read-only snapshots evaluated after the receiver and before traversal; captured arrays may be indexed or passed to matching array helpers, and the lambda parameter shadows an outer binding with the same name. A helper with a mutable array parameter can change its private snapshot for later callback invocations without changing the caller's array. Brace blocks support the same scalar locals, control flow, string expressions, queries, and helper calls as string-array map blocks; every path must return a bool or throw. The item and captures are read-only. Set captures are described below; other managed values and global-initializer captures remain unsupported. Results preserve source order and duplicates in an independent array; empty input skips the callback. If a callback throws, captured arrays, partial output, and an owned temporary source are released before the exception is rethrown.
  - For native `int[]`, a scalar predicate can use an `int` parameter, integer and boolean literals, arithmetic and bitwise/shift operators, comparisons, boolean operators, unary `-` and `!`/`not`, nested conditionals, and direct calls to declared top-level helpers with matching parameter types. Nested, forward-declared, and cached helpers are checked for exact arity and types; helper calls run only when the predicate expression evaluates them. The predicate can also read in-scope `int`, `bool`, and `string` bindings with the same snapshot and shadowing rules as `map`. Captured strings support `length()` and `is_empty()` queries and can be passed to declared helpers. It must return `bool`. Filtering preserves source order and duplicates, returns an independent owned `int[]`, and does not evaluate the predicate or its helpers for an empty source. For example, `values.filter(int item -> item > threshold && is_allowed(item))` selects values using scalar captures. String captures and string helper parameters are supported. Managed captures, helper results, and locals are described below. Brace blocks are also accepted for native `int[]` predicates. Their expressions use the scalar callback vocabulary above, plus string `length()`/`is_empty()` queries and string arguments to declared helpers. Blocks may use initialized scalar and managed locals, assignments, the scalar control-flow rules described for submitted workers, and declared helper calls. Every path must return `bool` or throw, with at least one value return. Loops and switches need a fallback return or throw. Local names are unique across the block, including the parameter and captures. The callback parameter is mutable for each item; captures are read-only snapshots. Filtering preserves the original input item even when the block assigns to its local parameter. Top-level global initializers may capture uniquely declared global `int` and `bool` bindings using the same receiver-first snapshot rules; other capture types remain unsupported.
  - Example: `lines.filter(string line -> !line.trim().is_empty())`

- Native `int[]` `map` and `filter` also accept a bare visible helper name as
  the callback. The helper must have exactly the signature `int(int)` for
  `map` or `bool(int)` for `filter`; ordinary, cached, and same-module
  private helpers are supported. The helper is called once for each item, and
  empty input skips all calls. This name is a compile-time callback designator,
  not a runtime function value. Local helper references, function variables,
  and helpers with other signatures are rejected.

- Native `int[]` `map` and `filter` callbacks can capture one or more visible `string[]` and `bool[]` bindings, alongside the existing scalar and string captures. Each captured array is cloned once after the receiver is evaluated and before traversal; it remains read-only in the callback. The callback may index the captured arrays; captured arrays can also be passed to matching scalar-result helpers through `const string[]` or `const bool[]` parameters. A helper can forward a const array parameter to a mutable helper; such mutation affects the private snapshot during traversal, not the caller's array. The compiler releases the snapshots and partial result if a callback throws. Capturing arrays in top-level global initializers remains unsupported.

- Native `int[]` `map` and `filter` callbacks can also capture one or more visible `int[]` bindings. Each capture is a read-only snapshot cloned after the receiver is evaluated and before traversal. Callback expressions and blocks may index the snapshots, and scalar values read from them may be passed to declared helpers. Snapshots and partial results are released if a callback throws. Whole captures may be passed to matching scalar-result helpers through `const int[]` parameters.
- Native `int[]` `map` and `filter` callbacks can also capture one or more visible `int[][]` bindings. Each capture is a read-only deep snapshot cloned after the receiver is evaluated and before traversal. Callback expressions and blocks may index the snapshots to access integer elements. Snapshots and partial results are released if a callback throws. Whole captures may be passed to matching scalar-result helpers through `const int[][]` parameters; indexed rows may be passed as `const int[]`.
- Native `int[]` `map` and `filter` callbacks can also capture one or more visible `bool[][]` bindings. Each capture is a read-only deep snapshot cloned after the receiver is evaluated and before traversal. Callback expressions and blocks may index the snapshots to access boolean elements. Snapshots and partial results are released if a callback throws. Whole captures may be passed to matching scalar-result helpers through `const bool[][]` parameters; indexed rows may be passed as `const bool[]`.
- Native `int[]` `map` and `filter` callbacks can also capture one or more visible `string[][]` bindings. Each capture is a read-only deep snapshot cloned after the receiver is evaluated and before traversal; strings remain shared immutable values. Callback expressions and blocks may index the snapshots to read strings or query rows. Whole captures may be passed to matching scalar-result helpers through `const string[][]` parameters; indexed rows may be passed as `const string[]`. Snapshots and partial results are released if a callback throws. Top-level global initializer captures remain limited to `int` and `bool`.

- In ordinary function bodies, integer-array `map` and `filter` callbacks
  can also capture records, record arrays and grids, maps, and sets of
  integers, strings, integer arrays, or records. The compiler snapshots
  these values once after evaluating the receiver. A helper that changes
  the original collection during traversal does not change the snapshot.
  Global initializers still allow only `int` and `bool` captures.
- Helpers can take `int`, `bool`, and `string` arguments. Declare collection
  and record parameters `const` when passing them from a callback. Helpers
  can return strings, arrays, grids, records, maps, or sets for use within
  the callback. A block can store these results in typed locals and reassign
  a mutable local to another value of the same type. Captures are read-only.
  The final result must still be `int` or `string` for `map` and `bool` for
  `filter`.

  ```tb
  int[] ids = [0, 1, 2]
  string[] names = ['Ada', 'Bo', 'Cy']
  set<string> allowed = {'Ada', 'Cy'}
  int[] selected = ids.filter(i -> allowed.contains(names[i]))
  string[] labels = selected.map(i -> {
      string name = names[i]
      return name + ' #' + i
  })
  ```

- Native `string[]` `map` and `filter` callbacks may capture one or more visible `set<string>` values in ordinary function bodies, in expression or block form. Each captured set is cloned once after the receiver is evaluated and before traversal; callback code sees a read-only snapshot and may query `allowed.contains(word)`. The snapshots and any partial result are released on normal completion or when a callback throws. Capturing sets in top-level global initializers, `set<int>`, and record sets remains unsupported.

- flat_map(arr: T[], item -> U[]) -> U[]
  - Transform each element into an array and flatten the results by one level.
  - On one-dimensional arrays of scalars or declared records, use a named
    function, expression lambda or brace block returning a scalar or record
    array. The input and result element types can differ. For example,
    `points.flat_map(p -> [p.x, p.y])` collects both coordinates of each
    point in order. `ids.flat_map(i -> [Point(i, 0)])` builds a `Point[]`.
    For example, `prices.flat_map(p -> [p, p])` repeats each decimal twice.
    Given `string[] words(string line)`,
    both `lines.flat_map(words)` and `flat_map(lines, words)` concatenate the
    chunks in input order.
  - For integer and string inputs with `int[]`, `bool[]`, `string[]` or specialized `edges_for_point`
    `Edge[]` results, the runtime checks the combined length before appending
    each chunk. If the result would exceed 2,147,483,647 elements, it aborts.
  - Example: `range(n).flat_map(int i -> edges_for_point(points, i))`
  - Return array literals or declared helper results. Every nonthrowing block path must return the same chunk type. An empty `[]` adopts the type of the other chunks. If every return is an empty literal, the result defaults to the receiver type.
  - Callbacks may capture `int`, `bool` and `string` values as read-only snapshots taken after evaluating the receiver. Callbacks may also capture `num` when the input contains booleans, decimals or records, or the chunks contain decimals or records. Managed collection captures and callbacks in global initializers are unsupported.
  - The result is independent of the chunks. Empty input skips the callback. If a callback throws, the runtime releases the partial result and any owned temporary receiver before rethrowing.

- sum(arr: int[] | bool[]) -> int
- sum(arr: num[]) -> num
  - One-dimensional integer, decimal and boolean arrays support `sum(values)` and `values.sum()`. Grids are not flattened implicitly. `true` contributes 1 and `false` contributes 0; empty arrays sum to 0. Runtime calls borrow the array and do not modify it. Constant arrays may be folded at compile time. A recognized owned array temporary used only by a direct or UFCS sum query is released after the scalar result is computed; named or reused arrays remain available.
  - For a named `int[]`, the compiler can evaluate `numbers.filter(x -> x > 0).map(x -> x * x).sum()` in one loop without intermediate arrays. Both lambdas must be scalar expressions using only their own parameter and literals, returning `bool` and `int` respectively. Calls, captures, indexing, division and remainder retain separate stages so callback effects and errors occur in their original order.
  - When a lowercase record named `sum` is declared, direct `sum(value)` calls construct that record, including when `value` is an `int[]` or `bool[]`. UFCS calls such as `values.sum()` and `flags.sum()` remain native array aggregation. Without a `sum` record, direct `sum(int[])` and `sum(bool[])` keep native builtin precedence over a same-named user function. A matching one-argument `sum` function can provide type context for an empty array literal; native types still use the builtin, while other supported array types call the user function.

- abs(x: int | num) -> int | num — returns the value's magnitude and preserves a `num` value's decimal scale.
  - Runtime lowering supports both `int` and `num` values; `value.abs()` is also supported through UFCS. Known invalid argument types and arity are rejected during type refinement; UFCS requires an `int` or `num` receiver and no explicit arguments.
  - A direct call to a same-named user function takes precedence when its exact signature differs from the native one-argument `int` or `num` signature; bare empty array arguments receive the matching parameter's type. Native numeric `abs` keeps precedence for those one-argument types.

- min(a: int | num, b: int | num) -> int | num
  - Return the smaller value. Runtime lowering supports same-type `int` and `num` operands; `num` keeps the selected operand's scale. Equal values select the right operand.
  - Two numeric operands use the builtin; other direct calls may use an exactly matching user-defined `min` function. Empty array arguments are inferred from that function signature.
  - The UFCS form `a.min(b)` requires one explicit argument with the same
    `int` or `num` type as the receiver. Known receiver, argument, and arity
    mismatches are diagnosed before LLVM generation; an exactly matching
    user-defined UFCS call remains available when the numeric builtin signature
    does not match.

- max(a: int | num, b: int | num) -> int | num
  - Return the larger value. Runtime lowering supports same-type `int` and `num` operands; `num` keeps the selected operand's scale. Equal values select the right operand.
  - Two numeric operands use the builtin; other direct calls may use an exactly matching user-defined `max` function. Empty array arguments are inferred from that function signature.
  - The UFCS form `a.max(b)` follows the same receiver, argument, and dispatch
    rules as `a.min(b)`; both forms are supported for `int` and `num`.

- sqrt(x: int | num) -> num
  - Return the square root as `num`. Constant inputs are folded at compile time.
  - Direct native calls require exactly one `int` or `num` argument; known
    incompatible types and wrong arity are rejected during type refinement.
  - A matching user-defined function takes precedence over the builtin. Empty
    native array literals use a matching function parameter for their type. With no
    same-name function, a matching `sqrt` record constructor also takes
    precedence. Nonmatching declarations leave the native numeric form available.

Set and map helpers

- map literal syntax: `{'a': 1, 'b': 2}` in a typed context such as `map<string, int> counts = {'a': 1};`
- In a typed map literal, the declared map value type also supplies the full type of a bare empty map entry. For example, `map<int, map<string, int>> groups = {1: {}, 2: {'leaf': 3}};` creates an empty `map<string, int>` at key `1`; it can be populated after insertion. This works in typed local and global declarations, reassignment, record construction and field replacement, and direct map-literal returns. Populated entry maps still need to match the declared value type.
- For native maps whose value type is `int[]`, `bool[]`, `num[]`, `string[]`, or a one-dimensional array of a declared record, the declared map type supplies the row type for bare empty array values in a direct map literal. This works with `int` and `string` keys and with supported direct `int[]`-key maps in typed declarations, reassignment, record construction and field replacement, direct map-literal returns, and unambiguous named map-parameter calls. For example, a function returning `map<int, Item[]>` may return `{seed: [], seed + 1: [Item(1, 'row')]}`. The record type must be declared; nested record-array ranks and arbitrary empty-array function arguments do not gain context from this rule.
- empty map literal: `map<string, int> counts = {};` The declared map type supplies the key and value types for local and global declarations, including `const map<string, int> counts = {};`, and when resetting an existing mutable typed map with `counts = {};`. A record field declaration also supplies the type for a bare empty map passed directly to that record's constructor or assigned to an existing mutable map field, such as `Box box = Box({});` and `box.counts = {};`. A direct `return {};` in a function returning a native map also uses its declared return type. This includes maps with `int` or `string` keys and scalar, array, nested-map, or record values supported by the native backend.
- When assigning through a map subscript, the declared map value type supplies the type of a bare empty `[]` for `int[]`, `bool[]`, `num[]`, `string[]`, and one-dimensional declared-record-array values, or a bare empty `{}` for map values. For example, `rows['row'] = [];` works for `map<string, Item[]> rows` when `Item` is declared, and `labels[key] = [];` works for `map<int[], string[]> labels`. `groups[key] = {};` works when the map value is itself a map. The empty literal must be the direct assignment value; populated literals and other expressions still need a matching type.
- `map<K, V>` supports cache-stringifiable keys such as `int`, `string`, arrays, and records with cache-stringifiable fields; the native backend currently supports `int` and `string` subscript keys.
- Native maps with `int[]` values snapshot borrowed arrays when values are inserted by literal or subscript assignment, and transfer owned literals and call results into the map. Map copies clone those arrays, and replacing a stored value releases its previous owned array after preparing the replacement. For native `map<int, int[]>` and `map<string, int[]>`, `values()` returns an owned `int[][]` snapshot in map insertion order. Each row is an independent mutable copy, including for const maps; updating a key keeps its existing position. Empty typed maps return a valid empty `int[][]`. Native `map<int, string[]>`, `map<string, string[]>`, and `map<int[], string[]>` return an owned, independent mutable `string[][]` snapshot in insertion order. Each row is copied and its immutable managed strings remain valid independently of the map. Empty maps work, and updating a key keeps its original position. Native `map<int, bool>` and `map<string, bool>` return an owned, independent mutable `bool[]` snapshot in insertion order, including for const and empty maps. Updating a key keeps its original position. For an `int[][]` or `string[][]` result, bind it before indexing a row, for example `int[][] rows = counts.values(); print(rows[0][0]);`; a `bool[]` result can be indexed directly.
- For maps with one-dimensional integer-backed enum-array values, `values()` uses the same `int[][]` result as the normalized `map<K, int[]>` representation. It is an owned snapshot whose rows can be mutated independently of the map. This result type does not add `Enum[][]` declarations.
- For `map<int, bool>`, `map<int, string>`, `map<int, int[]>`, `map<int, string[]>`, `map<int, int[][]>`, `map<int, string[][]>`, `map<int, Record>`, `map<int, Record[]>`, and maps whose values are maps, a repeated integer key replaces its value with the last value while keeping the key's first insertion position. This applies to mutable, const, and global literals. Each value expression is still evaluated. Map-valued maps support duplicate replacement and normal map ownership, but do not gain `values()` enumeration for their nested maps.
- String-keyed map literals also keep the first insertion position and use the last value for duplicate keys. For managed values, the replacement is prepared before the map releases its previous owned value; every value expression is still evaluated. This applies to native strings, arrays, grids, records, and nested maps.
- Native maps may also store record arrays. A borrowed `Record[]` value is copied when inserted by literal or subscript assignment; owned array temporaries transfer. Map copies clone stored record arrays, and indexed replacement prepares the new value before releasing the old one. For string-keyed record-array maps, the subscript key is evaluated before the assigned value, so an RHS that replaces the row cannot invalidate a key borrowed from that row. The existing record-array clone copies the array and clones owned records while preserving borrowed record elements. Record-array map values do not add a `values()` result type.
- For native `map<int, V>` with any supported value type, `counts.int_keys()` returns an independent `int[]` snapshot in the same order as `counts.keys()`. The latter still returns text keys. Snapshot order is based on the map table and can change as the map grows.
- Native maps with `int` or `string` keys may also store `int[][]` and `string[][]`. Borrowed grids are copied when inserted by literal or subscript assignment; owned grid temporaries transfer. Map copies clone both the outer array and its rows, and indexed replacement prepares the new grid before releasing the old one, including self-assignment. String-keyed grid assignments preserve a key borrowed from a stored grid if the right-hand side replaces that grid. These map values do not add a `values()` result type.
- Native maps with `int` or `string` keys may store `bool[]`, as does direct `map<int[][], bool[]>`. Borrowed rows are copied when inserted by literal or subscript assignment; owned literals and call results transfer. Map copies clone stored rows, and replacement prepares the new row before releasing the old one, including self-assignment. Duplicate keys in literals keep their first insertion position and use the last row value. `values()` returns an owned `bool[][]` snapshot in insertion order, with independent copies of each row; empty maps return an empty grid. This result supports local and global bindings, compatible function parameters and returns, length and `is_empty` queries, row indexing, boolean indexing/assignment, and independent deep copies with `copy(grid)` or `grid.copy()`. A direct scalar read such as `flags.values()[0][0]` is supported; bind a returned grid before using a row as an array. Record fields are supported.
- map.keys() -> `K[]`
- `map.get_or_insert(key, default)` returns the value already stored for
  `key`, or inserts and returns the default if the key is absent. The
  default expression is evaluated once even when the key exists. Mutable
  defaults are copied on insertion, and the result can be used to mutate the
  stored value directly, as in `graph.get_or_insert(node, []).push(neighbor)`.
  The receiver must be mutable and outlive the result. Ordinary subscript
  reads retain their non-inserting behavior.
- map.values() -> `V[]`
  - For the native `map<int, int[]>` and `map<string, int[]>` forms, this returns owned `int[][]` snapshots in insertion order. For native `map<int, string[]>`, `map<string, string[]>`, `map<int[], string[]>`, and `map<int[][], string[]>`, this returns owned `string[][]` snapshots; each mutable row is copied, while its immutable managed strings remain valid independently of the map. For native `map<int, bool>` and `map<string, bool>`, it returns an owned `bool[]` snapshot in insertion order. For `map<int, bool[]>`, `map<string, bool[]>`, and `map<int[][], bool[]>`, it returns an owned `bool[][]` snapshot with independently copied rows. These forms support const and empty maps, and later map or snapshot mutations do not affect the other. Other map value families keep their existing behavior.
- contains(map<K, V>, key: K) -> bool
  - Return `true` when `key` exists in the map, including keys whose values are zero or empty strings. Also available as `map.contains(key)`, `key in map`, and the inverse `key not in map`, for mutable and const maps. Empty maps and missing keys return `false`. Queries borrow the key and leave keys, values, and length unchanged; the query key must match the map key type.
- Set literals support cache-stringifiable complex values such as arrays and records, for example `set<Row> rows = {Row(1, 2)};`

Hashing, misc

- hash(v) -> int
  - Compute integer hash for `int`, `num`, `string` and arrays; UFCS sugar `v.hash()`.

- range(n) -> int[]
  - `range(end)` yields integers `0`..`end-1`; a non-positive end produces an empty array.

- range(start, end) -> int[]
  - Yields `start`..`end-1`, including negative values. Equal or reversed bounds produce an empty array, including at the signed integer limits. The span must fit the supported `int[]` length (at most `2147483647` elements); a larger span aborts before allocating or filling the array. If `int[]` allocation fails, the process aborts before using the result.

- range(start, end, step) -> int[]
  - Evaluates the three integer arguments once from left to right and yields values from `start` toward the exclusive `end`, advancing by `step`. A positive step yields an ascending sequence; a negative step yields a descending sequence. A zero step aborts. Equal bounds or a step pointing away from the end produce an empty array. The resulting length must fit the supported `int[]` length (at most `2147483647` elements); a larger result aborts before allocating or filling the array. Count and value arithmetic handle the full signed 64-bit domain, including a step of `-9223372036854775808`. A direct ordinary `for` loop over this call uses a checked count and scalar loop state, without creating the array; other uses produce the array.

Regular expressions

The compiler includes a byte-oriented regular expression module. Import it with
`import regex;`, for example:

```tb
import regex;

int main():
    Regex pattern = regex_compile('(ab|c)+')
    if (pattern.valid):
        print(regex_match(pattern, 'abc'))  # true
```

`RegexPostfix` and `RegexRepeat` are private parser implementation records;
importing `regex` does not expose their names to callers. Programs that used
these implementation types directly must use their own types instead.

`regex_match` checks the entire string; `regex_contains` returns true when any
substring, including an empty substring, matches. `regex_find_start` returns
the earliest byte offset where a substring matches, including empty matches,
or `-1` for no match or an invalid compiled program. Compiled programs can be
reused. Search scans the input once with a parallel NFA and retains the earliest
start that reaches each state at each boundary; it does not return the first
match encountered if an earlier-start path may still match later.
`regex_find_start_from(program, text, start)` applies the same search while
accepting matches only at or after the byte offset `start`. It returns `-1` if
the program is invalid, no match qualifies, or `start` is outside
`[0, text byte length]`. An offset equal to the text length can match an empty
substring. `^` and `$` remain anchored to the complete original text, including
`$` immediately before a final LF. `regex_find_start` is equivalent to calling
`regex_find_start_from` with offset 0. Each call uses O(n*m) time and O(n+m)
additional memory; repeated calls may rescan the text.
`regex_find(program, text)` returns a `RegexMatch` record containing `matched`,
`start`, and `end`. The positions are byte offsets and `end` is exclusive.
`regex_find_from(program, text, start)` searches from the specified byte
offset, with the same valid offsets and whole-text anchor rules as
`regex_find_start_from`. Both return `RegexMatch(false, -1, -1)` for an invalid
program, an invalid offset, or no match. An empty match has equal start and end.
They choose the earliest starting position, then the first alternative and
greedy repetition according to their pattern order. For example, `a|aa`
matches one byte of `aa`, while `aa|a` matches two. These functions return
the whole-match span without captures.
Use `regex_match_captures_at(program, text, start)` for the same exact-start
match with capture group spans. Its result follows the same capture and error
rules as `regex_find_captures_from`.

`regex_match_at(program, text, start)` returns a `RegexMatch` span for a match
that begins exactly at the given byte offset. It follows the same match priority
and whole-text anchor rules as `regex_find_from`. Misses, invalid offsets, and
invalid patterns return a span with `matched == false` and both offsets set to `-1`.

`regex_find_all(program, text)` returns all non-overlapping `RegexMatch` spans
in increasing byte-offset order. `regex_find_all_from(program, text, start)`
starts the first search at that byte offset and follows the same offset
validation and whole-text anchor rules as `regex_find_from`. Invalid programs,
invalid offsets, and no matches produce an empty array. After a nonempty match,
the next search starts at its exclusive end. After an empty match before the
text end, it starts one byte after the match start; an empty match at the text
end is included once and ends the search. Thus an empty regex on `abc` yields
spans `[0, 0)`, `[1, 1)`, `[2, 2)`, and `[3, 3)`. Captured groups are not
included. Each later search reuses `regex_find_from` and may rescan the input;
for k matches, the work can be O((k+1)*n*m^2), plus bracket scans, with
O(n+m^2) working space in addition to the output.
`pattern.regex_find_n_captures(text, limit)` and
`pattern.regex_find_n_captures_from(text, start, limit)` return at most that many
capture records in the same order as `regex_find_all_captures_from`. Zero
returns an empty array. A negative limit raises
`regex_find_n_captures: negative match limit`.

`pattern.regex_find_n(text, limit)` returns at most `limit` match spans.
`pattern.regex_find_n_from(text, start, limit)` starts at a byte offset.
Both follow the same priority, anchors, and empty-match rules as
`regex_find_all_from`. Zero returns an empty array, and negative limits
raise `regex_find_n: negative match limit`.

`regex_count(program, text)` counts non-overlapping matches without building
an array of spans. `regex_count_from(program, text, start)` starts at a byte offset.
Both use the same match ordering, anchor rules and empty-match progression as
`regex_find_all_from`. Invalid patterns, invalid offsets and misses return zero.
`regex_replace(program, text, replacement)` replaces every prioritized,
non-overlapping match from left to right and preserves the intervening text.
`regex_replace_from(program, text, replacement, start)` begins searching at the
specified byte offset and leaves all earlier bytes unchanged; offset validation
and whole-text anchor rules match `regex_find_all_from`. An invalid offset,
invalid program, or no matches returns the original text. `regex_replace` is
equivalent to `regex_replace_from` with offset 0.
`pattern.regex_replace_n(text, replacement, limit)` replaces at most `limit`
matches from the left, following the same rules for captures and empty matches.
Zero returns the original text. A negative limit raises
`regex_replace_n: negative replacement limit`.

`regex_replace_first(program, text, replacement)` replaces only the first
prioritized match. `regex_replace_first_from(program, text, replacement, start)`
starts at the given byte offset, preserving the text before the match. They use
the same replacement syntax, original-text anchors, invalid-input behavior,
and capture-search limits as the replace-all forms. An empty match inserts the
replacement once at its boundary. For example,
`regex_replace_first(regex_compile('a'), 'aba', 'X')` returns `'Xba'`.
`pattern.regex_replace_at(text, replacement, start)` replaces a single match beginning exactly at the given byte offset. It uses the same capture substitutions and whole-input anchors as the other replacement functions. A miss or invalid offset returns the original text.
`$0` expands to the whole match; `$1`, `$2`, and later decimal references
expand captures numbered in opening-parenthesis order. References consume all
following digits, so `$12` means group 12. A missing or nonparticipating group
expands to an empty string. `$$` emits a literal `$`; a `$` not followed by a
digit or another `$` stays literal, and backslashes have no special meaning.
For example, `regex_replace(regex_compile('(a)(b)'), 'ab ab', '$2-$1')`
returns `'b-a b-a'`. If the replacement has no numeric group reference,
replacement still uses the span-search path, so it does not acquire the
capture matcher’s 12-active-repeat limit; `$$` still escapes a dollar there.
With numeric references, each match uses the prioritized capture search and
inherits its 12-active-repeat limit. An invalid program or no matches returns
the original text. Empty matches use the same byte-boundary progress as
`regex_find_all`, including one insertion at the end boundary. Anchors continue
to refer to the complete original input. For example,
`regex_replace(regex_compile('a+'), 'aa baaa', 'X')` returns `'X bX'`.
For example, `regex_replace_from(regex_compile('a'), 'baac', 'X', 2)` returns
`'baXc'`.
The span search uses ordered NFA paths and tracks progress through nested
repetitions. It processes at most O(m^2) distinct states at each input boundary;
with amortized constant-time map operations this is O(n*m^2) work, plus bracket
class scans, and O(n+m^2) additional memory. Repeated calls can rescan the text.
`regex_find_captures(program, text)` and
`regex_find_captures_from(program, text, start)` return a `RegexCapture` with
`matched`, `starts`, and `ends` fields. Group 0 is the whole match; parentheses
are numbered from 1 in opening order. Each position is a byte offset, and end
positions are exclusive. A group that did not participate has start and end
`-1`; repeated groups retain their last participating capture. An invalid
program or offset, or no match, returns `matched = false` and empty position
arrays. `regex_group(capture, text, index)` extracts a group's bytes from the
original text. It returns an empty string for a nonparticipating group, an
invalid index, or invalid positions. Use `capture.regex_group_matched(index)`
to distinguish a participating empty group from an absent group. The predicate
checks the stored span, while extraction also checks the supplied text length.
Capture matching supports at most
12 simultaneously active repetitions. If matching visits a path that enters a
13th repetition, it raises `regex captures: repeat nesting exceeds 12`. A path
discarded by match priority is not visited. The existing boolean and span APIs
do not have this capture-specific limit. Capture matching also raises
`regex captures: program too large` or `regex captures: thread buffer too large`
if its checked index or buffer limits are exceeded. It tracks positions and
first-iteration flags separately for matching paths. With at most 4,096 flag
combinations it uses O(n*m^2*g) work, plus bracket scans, and O(n+m^2*g)
additional memory, where g includes group 0. The fixed factor 4,096 can matter
for deeply nested repetitions. As with span search, the hash-map bound assumes
amortized constant-time operations.
`regex_match_captures(program, text)` uses the same result type but requires a
full-string match. It considers later alternatives when an earlier one matches
only a prefix; for example `(a|ab)` captures `ab` when matching `ab` in full.
`regex_find_all_captures(program, text)` returns a `RegexCapture[]` for all
non-overlapping matches. `regex_find_all_captures_from(program, text, start)`
starts at the specified byte offset. Each result has the same prioritized
captures as `regex_find_captures_from`, and the returned position arrays are
independent. Invalid programs or offsets and no matches produce an empty array.
The next search begins at the end of a nonempty match, or one byte after an
empty match; an empty match at the end is included once. Anchors refer to the
whole original text. These functions inherit the capture search's limits and
exceptions; repeated searches may rescan the input.
For example, `regex_find_all_captures(regex_compile('(a)(b)?'), 'ab a')`
returns two results; group 2 is `b` in the first and nonparticipating in the
second.
Splitting with a regex repeatedly searches the original text, so anchors retain
their whole-text meaning. Empty matches split at that byte boundary, then the
next search begins one byte later; that byte remains in the next field. An
empty match at the end is processed once. A nonempty alternative at the same
boundary after an empty match is skipped. For example, splitting `abc` with an
empty regex gives `['', 'a', 'b', 'c', '']`. Each capturing group contributes
its captured text after the preceding field, in opening-parenthesis order; a
nonparticipating group contributes an empty string. For example, splitting
`a,b;c` with `(,)|(;)` gives `['a', ',', '', 'b', '', ';', 'c']`.
Because repeated searches materialize the original text and may rescan
it, k matches can take O((k+1)*n*m^2) work, plus bracket scans, and O(n+m^2)
working space in addition to the output.
`regex_escape(text)` returns regex source that matches the input bytes literally,
escaping regex metacharacters, including anchors and bracket/count delimiters.
It is useful when composing a pattern from dynamic text. For example,
`regex_compile('^' + regex_escape('a.b') + '$')` matches `a.b` literally.
The result is a sequence of literal atoms, so a quantifier appended afterward
applies to its final atom. Empty input remains empty. Patterns support literal
bytes, `.` (any byte, including newline), concatenation, `|`, parentheses, and
the quantifiers `*`, `+`, `?`, `{n}`, `{n,}`, and `{n,m}`.
Parentheses group expressions and supply captures to the capture-search
functions. Counted repetition uses
nonnegative decimal bounds: `{n}`
requires exactly n matches, `{n,}` at least n, and `{n,m}` between n and m
inclusive. Bounds must be at most 1,000 and the expanded postfix expression
for a pattern containing counted repetition may have at most 20,000 tokens.
Malformed, reversed, or stacked repetitions are invalid. An empty pattern matches
only an empty string. Empty groups, empty alternatives, unmatched parentheses,
and dangling backslashes are invalid. Outside bracket classes, `]}` are reserved
and invalid when unescaped; `{` begins counted repetition. `^` and `$` are
zero-width assertions: `^` matches the absolute start of the input, and `$`
matches its absolute end or the position immediately before a final LF. They
can appear in groups and alternations. Bare assertions cannot be quantified,
but a grouped assertion can be. Multiline mode is not supported. A backslash may escape
`\`, `.`, `|`, `*`, `+`, `?`, `(`, `)`, `[`, `]`, `{`,
`}`, `^`, or `$` to match that character literally. The escapes `\d`, `\w`,
and `\s` match one ASCII digit, word byte (letter, digit, or underscore), and
whitespace byte (space, tab, LF, VT, FF, or CR), respectively. `\D`, `\W`,
and `\S` match the complements of those byte classes. Other escapes are invalid.
Bracket classes match a single byte: `[abc]` matches any listed byte,
`[a-z]` matches an inclusive byte range, and `[^0-9]` negates the class.
Classes can contain the predefined escapes above. A hyphen is literal first or
last, or when escaped as `\-`; `\]` and `\\` match a literal closing bracket
and backslash. A caret is literal except at the beginning. Ranges require literal
byte endpoints in ascending order. Empty, unclosed, reversed, malformed, and
unsupported-escape classes are invalid. Class matching scans its members for
each active state; it does not use recursive backtracking.
The `valid` field is false for an invalid pattern, and matching it returns false.
For inputs of at least 128 bytes, `regex_match` and `regex_contains` can use a
bounded per-call transition cache for unanchored programs of at most 63 states
built from literals, dots, groups, alternation, and repetitions. The general
matcher handles other programs and takes over if more than eight distinct
transitions are needed. Program fields are checked on each call, so changes to
public `Regex` fields are honored.
`regex_match` copies the input before scanning, either as one managed string or
as an array of one-byte strings on the cached path. It uses O(n) additional
memory and copies the whole input even when the first byte cannot match; inputs
larger than 2,147,483,647 bytes use the general path without a separate
array-length limit. `regex_contains` and `regex_find_start` materialize the
input as a temporary `string[]` of one-byte strings before scanning, also using
O(n) additional memory; this array is limited to 2,147,483,647 bytes, and longer
input aborts. The NFA active and start-position arrays use O(m) additional
memory. General NFA work is O(n * m), where n is the input byte length and m is
the number of compiled states, plus scans of bracket-class members for matching
active states.
The compiler embeds the module, so it does not need a separate file at runtime.
The names `regex`, `random`, `uuid`, `strings`, `union_find`, `process` and
`filesystem` are reserved for built-in modules;
other module imports continue to resolve relative to the importing source file.

14. Examples

- Read lines and print numbered:

```tb
int main(string[] args):
    string[] lines = read_lines('input.txt')
    for (int i : range(lines.length())):
        print(i + ': ' + lines[i])
```

- Record usage:

```tb
record Person(string name, int age);

int main(string[] args):
    Person p = Person('Alice', 30)
    print(p.name + ' is ' + p.age)
```
