#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "symtab.h"

static Symbol *head = NULL;
static Symbol *tail = NULL;

static void copy_str(char *dest, const char *src, size_t max_len) {
    if (!src) {
        dest[0] = '\0';
        return;
    }
    strncpy(dest, src, max_len - 1);
    dest[max_len - 1] = '\0';
}

void symtab_init(void) {
    symtab_free();
    head = NULL;
    tail = NULL;
}

Symbol *symtab_lookup(const char *name, const char *scope) {
    const char *sc = scope ? scope : "GLOBAL";
    Symbol *curr = head;

    while (curr != NULL) {
        if (strcmp(curr->name, name) == 0 && strcmp(curr->scope, sc) == 0) {
            return curr;
        }
        curr = curr->next;
    }
    return NULL;
}

Symbol *symtab_lookup_global(const char *name) {
    Symbol *curr = head;

    while (curr != NULL) {
        if (strcmp(curr->name, name) == 0) {
            return curr;
        }
        curr = curr->next;
    }
    return NULL;
}

Symbol *symtab_insert(const char *name, SymbolKind kind, DataType type,
                      const char *value, int size, int dim1, int dim2,
                      const char *scope) {
    const char *sc = scope ? scope : "GLOBAL";

    if (symtab_lookup(name, sc) != NULL) {
        return NULL;
    }

    Symbol *node = (Symbol *)malloc(sizeof(Symbol));
    if (!node) {
        fprintf(stderr, "Error: memory allocation failed in symbol table\n");
        exit(EXIT_FAILURE);
    }

    copy_str(node->name, name, sizeof(node->name));
    node->kind = kind;
    node->type = type;
    copy_str(node->value, value, sizeof(node->value));
    node->size = (size > 0) ? size : 1;
    node->dim1 = dim1;
    node->dim2 = dim2;
    copy_str(node->scope, sc, sizeof(node->scope));
    node->address = -1;
    node->is_initialized = (value && value[0] != '\0') ? 1 : 0;
    node->next = NULL;

    if (head == NULL) {
        head = node;
        tail = node;
    } else {
        tail->next = node;
        tail = node;
    }

    return node;
}

Symbol *symtab_insert_if_absent(const char *name, SymbolKind kind,
                                DataType type, const char *value,
                                const char *scope) {
    Symbol *existing = symtab_lookup(name, scope);
    if (existing != NULL) {
        return existing;
    }
    return symtab_insert(name, kind, type, value, 1, 0, 0, scope);
}

void symtab_set_type(Symbol *sym, DataType type, int size) {
    if (!sym) return;
    sym->type = type;
    if (size > 0) {
        sym->size = size;
    }
}

void symtab_set_dimensions(Symbol *sym, SymbolKind kind, int dim1, int dim2) {
    if (!sym) return;
    sym->kind = kind;
    sym->dim1 = dim1;
    sym->dim2 = dim2;
}

void symtab_set_value(Symbol *sym, const char *value) {
    if (!sym) return;
    copy_str(sym->value, value, sizeof(sym->value));
    sym->is_initialized = 1;
}

void symtab_set_address(Symbol *sym, int address) {
    if (!sym) return;
    sym->address = address;
}

const char *symtab_kind_str(SymbolKind kind) {
    switch (kind) {
        case KIND_IDF:     return "IDF";
        case KIND_CONST:   return "CONST";
        case KIND_VAR:     return "VAR";
        case KIND_ARRAY:   return "ARRAY";
        case KIND_MATRIX:  return "MATRIX";
        case KIND_ROUTINE: return "ROUTINE";
        case KIND_PROGRAM: return "PROGRAM";
        default:           return "UNKNOWN";
    }
}

const char *symtab_type_str(DataType type) {
    switch (type) {
        case TYPE_UNDEFINED: return "-";
        case TYPE_INTEGER:   return "INTEGER";
        case TYPE_REAL:      return "REAL";
        case TYPE_LOGICAL:   return "LOGICAL";
        case TYPE_CHARACTER: return "CHARACTER";
        default:             return "UNKNOWN";
    }
}

void symtab_print(void) {
    Symbol *curr = head;

    printf("\n========================================= SYMBOL TABLE =========================================\n");
    printf("| %-14s | %-8s | %-10s | %-6s | %-10s | %-12s | %-12s | %-4s |\n",
           "Name", "Kind", "Type", "Size", "Dimensions", "Value", "Scope", "Addr");
    printf("|----------------|----------|------------|--------|------------|--------------|--------------|------|\n");

    while (curr != NULL) {
        char dims[16];
        if (curr->dim2 > 0) {
            snprintf(dims, sizeof(dims), "(%d,%d)", curr->dim1, curr->dim2);
        } else if (curr->dim1 > 0) {
            snprintf(dims, sizeof(dims), "(%d)", curr->dim1);
        } else {
            snprintf(dims, sizeof(dims), "-");
        }

        printf("| %-14s | %-8s | %-10s | %-6d | %-10s | %-12s | %-12s | %-4d |\n",
               curr->name,
               symtab_kind_str(curr->kind),
               symtab_type_str(curr->type),
               curr->size,
               dims,
               curr->value[0] ? curr->value : "-",
               curr->scope,
               curr->address);

        curr = curr->next;
    }
    printf("================================================================================================\n\n");
}

void symtab_free(void) {
    Symbol *curr = head;
    while (curr != NULL) {
        Symbol *next = curr->next;
        free(curr);
        curr = next;
    }
    head = NULL;
    tail = NULL;
}