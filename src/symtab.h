#ifndef SYMTAB_H
#define SYMTAB_H

typedef enum {
    KIND_IDF,
    KIND_CONST,
    KIND_VAR,
    KIND_ARRAY,
    KIND_MATRIX,
    KIND_ROUTINE,
    KIND_PROGRAM
} SymbolKind;

typedef enum {
    TYPE_UNDEFINED,
    TYPE_INTEGER,
    TYPE_REAL,
    TYPE_LOGICAL,
    TYPE_CHARACTER
} DataType;

typedef struct Symbol {
    char name[64];
    SymbolKind kind;
    DataType type;
    char value[128];
    int size;
    int dim1;
    int dim2;
    char scope[64];
    int address;
    int is_initialized;
    struct Symbol *next;
} Symbol;

void symtab_init(void);
Symbol *symtab_lookup(const char *name, const char *scope);
Symbol *symtab_lookup_global(const char *name);
Symbol *symtab_insert(const char *name, SymbolKind kind, DataType type,
                      const char *value, int size, int dim1, int dim2,
                      const char *scope);
Symbol *symtab_insert_if_absent(const char *name, SymbolKind kind,
                                DataType type, const char *value,
                                const char *scope);

void symtab_set_type(Symbol *sym, DataType type, int size);
void symtab_set_dimensions(Symbol *sym, SymbolKind kind, int dim1, int dim2);
void symtab_set_value(Symbol *sym, const char *value);
void symtab_set_address(Symbol *sym, int address);

const char *symtab_kind_str(SymbolKind kind);
const char *symtab_type_str(DataType type);
void symtab_print(void);
void symtab_free(void);

#endif