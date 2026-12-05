# C Compiler Front-End (Flex & Bison)

A compiler front-end implemented in **C** using **Flex** and **Bison** for a Fortran-inspired procedural language. It performs lexical analysis, LALR(1) syntax parsing, semantic verification, scoped symbol table management, and precise error reporting.

## Features

- **Lexical Analysis (`src/lexical.l`)**
  - Case-sensitive tokenization of keywords (`PROGRAM`, `ROUTINE`, `INTEGER`, `REAL`, `LOGICAL`, `CHARACTER`, `DIMENSION`, `IF/THEN/ELSE/ENDIF`, `DOWHILE/ENDDO`, `CALL`, `EQUIVALENCE`, `READ`, `WRITE`)
  - Fortran-style logical and relational operators (`.AND.`, `.OR.`, `.EQ.`, `.NE.`, `.GT.`, `.GE.`, `.LT.`, `.LE.`)
  - Multi-line comment handling (`% ... ;`)
  - Identifier length check (warning when exceeding 10 characters)
  - Accurate line and column tracking for error reporting

- **Syntax & Semantic Analysis (`src/parser.y`)**
  - Conflict-free LALR(1) grammar verified with `bison -d -v`
  - Operator precedence and associativity resolution
  - Scoped symbol resolution (`GLOBAL`, routine scopes, main program scope)
  - Type checking across expressions, assignments, conditions, and `ROUTINE` return values
  - Array/matrix dimension & bounds validation, `CALL` argument count checks, and constant division-by-zero detection
  - Shared memory address assignment for `EQUIVALENCE`

- **Symbol Table (`src/symtab.h`, `src/symtab.c`)**
  - Dynamic linked-list implementation storing variables, constants, strings (`CHARACTER*N`), 1D arrays, 2D matrices, routines, and memory addresses

## Project Structure

```text
c-compiler-flex-bison/
├── Makefile
├── README.md
├── src/
│   ├── lexical.l
│   ├── parser.y
│   ├── symtab.c
│   └── symtab.h
└── tests/
    ├── valid_program.txt
    └── error_cases.txt