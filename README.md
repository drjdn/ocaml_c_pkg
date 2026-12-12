Building portable OCaml bytecode embedded in a C project
========================================================

This repository illustrates how to create a portable C package from
 [OCaml](https://ocaml.org/) source code.  The OCaml code used was taken
 directly from the book [Real World OCaml](https://realworldocaml.org/) with a
 minor addition to add some IO (which necessitates inclusion of the unix
 library).  My only contribution here was to extract the OCaml bytecode runtime
 and unix library, which is ~5 MB from the OCaml compiler
 [source](https://github.com/ocaml/ocaml) and create the required Makefiles.  I
 did this to make things as simple to follow as possible while demonstrating how
 you would go about doing this in practice.  Hopefully others will find this
 useful.

Requirements
------------

The OCaml runtime and unix library is from OCaml version 5.3.0 and so you need
to have this version of the compiler on your system and a C compiler.  The
runtime uses POSIX threads, and links against `libzstd` when `configure` finds
it (it is only used for compressed marshalling, which the standard library's
`Marshal` module does not offer).  On Windows you can use
[Cygwin](https://cygwin.com/) or WSL; native MinGW builds are not supported.

Building
--------

Generate the C package by changing into the repo directory and running make:

```bash
$ cd ocaml_c_pkg
$ make
```

this will create a subdirectory called `pkg/` with the generated C code,
`main.c`, OCaml bytecode runtime source and `Makefile`.  To build the package:

```bash
$ cd pkg
$ make
```

If the build fails it likely means that the OCaml bytecode runtime isn't
supported on your particular platform.  In theory this should work on any system
with a functioning C compiler.

Testing
-------

The package also contains a test suite, so a new platform can be checked with
only a C compiler.  From `pkg/`:

```bash
$ make test
```

or, from the repo directory, `make test` regenerates the package first.  This
checks the output of `run`, then builds and runs the programs in `tests/`, each
an OCaml program embedded the same way as `run` and checking its own results:

* `test_stdlib`: containers, sorting, Printf/Format/Scanf, strings and UTF-8,
  numbers, exceptions, laziness, objects and classes, GADTs, Bigarray
* `test_gc`: minor and major collections, compaction, finalisers, weak
  pointers, ephemerons, large blocks and deep recursion
* `test_effects`: effect handlers (deep and shallow), continuations, fibers
* `test_domains`: parallel domains, atomics, mutexes and condition variables,
  domain-local state
* `test_marshal`: marshalling with sharing, cycles, closures and channels
* `test_unix`: files and directories, `fork`, pipes, processes, sockets,
  `select`, time and the environment
* `test_callback`: C stubs called from OCaml, and C calling OCaml after
  `caml_startup` (callbacks, exceptions, global roots), then `caml_shutdown`

The C side of every test program is `tests/harness.c`.  To add a test, put a
`tests/test_<name>.ml` that uses `Check` and ends with `Check.finish ()`.

License
-------

I've used the same license as the authors of Real World OCaml.  Of course the
OCaml bytecode runtime taken from the OCaml compiler is under its own license (LGPL
2.1) and a copy is included. 
