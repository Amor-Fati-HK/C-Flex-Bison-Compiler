%code requires {
    #include "symtab.h"

    typedef struct {
        DataType type;
        int is_const;
        int ival;
        double rval;
        char place[64];
    } ExprAttr;

    typedef struct {
        char name[64];
        Symbol *sym;
        int ndims;
    } LValAttr;
}

%code {
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern int yylex(void);
extern FILE *yyin;
extern int line_num;
extern int col_num;
extern const char *current_file;

void yyerror(const char *s);

static int error_count = 0;
static char current_scope[64] = "GLOBAL";
static DataType current_decl_type = TYPE_UNDEFINED;
static int next_address = 100;

typedef struct {
    char name[64];
    int param_count;
} RoutineMeta;

static RoutineMeta routines[64];
static int routine_count = 0;
static int current_arg_count = 0;

static int equiv_group_addr = -1;

static void semantic_error(const char *msg) {
    fprintf(stderr, "File \"%s\", line %d, character %d: semantic error (%s)\n",
            current_file, line_num, col_num, msg);
    error_count++;
}

static void register_routine(const char *name) {
    if (routine_count < 64) {
        strncpy(routines[routine_count].name, name, 63);
        routines[routine_count].name[63] = '\0';
        routines[routine_count].param_count = 0;
        routine_count++;
    }
}

static void inc_current_routine_params(void) {
    if (routine_count > 0) {
        routines[routine_count - 1].param_count++;
    }
}

static int get_routine_param_count(const char *name) {
    for (int i = 0; i < routine_count; i++) {
        if (strcmp(routines[i].name, name) == 0) {
            return routines[i].param_count;
        }
    }
    return -1;
}

static Symbol *declare_symbol(const char *name, SymbolKind kind, DataType type,
                              int size, int dim1, int dim2, const char *scope) {
    Symbol *existing = symtab_lookup(name, scope);
    if (existing != NULL) {
        if (existing->kind != KIND_IDF) {
            char msg[256];
            snprintf(msg, sizeof(msg), "redeclaration of '%s' in scope '%s'", name, scope);
            semantic_error(msg);
            return NULL;
        }
        existing->kind = kind;
        symtab_set_type(existing, type, size);
        symtab_set_dimensions(existing, kind, dim1, dim2);
        if (kind != KIND_ROUTINE && kind != KIND_PROGRAM) {
            symtab_set_address(existing, next_address);
            int elems = (dim1 > 0 ? dim1 : 1) * (dim2 > 0 ? dim2 : 1);
            next_address += elems * ((size > 0) ? size : 1);
        }
        return existing;
    }

    Symbol *placeholder = symtab_lookup(name, "GLOBAL");
    if (placeholder != NULL && placeholder->kind == KIND_IDF) {
        strncpy(placeholder->scope, scope, sizeof(placeholder->scope) - 1);
        placeholder->scope[sizeof(placeholder->scope) - 1] = '\0';
        placeholder->kind = kind;
        symtab_set_type(placeholder, type, size);
        symtab_set_dimensions(placeholder, kind, dim1, dim2);
        if (kind != KIND_ROUTINE && kind != KIND_PROGRAM) {
            symtab_set_address(placeholder, next_address);
            int elems = (dim1 > 0 ? dim1 : 1) * (dim2 > 0 ? dim2 : 1);
            next_address += elems * ((size > 0) ? size : 1);
        }
        return placeholder;
    }

    Symbol *sym = symtab_insert(name, kind, type, "", size, dim1, dim2, scope);
    if (sym && kind != KIND_ROUTINE && kind != KIND_PROGRAM) {
        symtab_set_address(sym, next_address);
        int elems = (dim1 > 0 ? dim1 : 1) * (dim2 > 0 ? dim2 : 1);
        next_address += elems * ((size > 0) ? size : 1);
    }
    return sym;
}

static Symbol *resolve_symbol(const char *name) {
    Symbol *sym = symtab_lookup(name, current_scope);
    if (sym != NULL) return sym;

    sym = symtab_lookup(name, "GLOBAL");
    if (sym != NULL && sym->kind != KIND_IDF) return sym;

    return NULL;
}

static int is_numeric(DataType t) {
    return t == TYPE_INTEGER || t == TYPE_REAL;
}

static int types_compatible_assign(DataType lhs, DataType rhs) {
    if (lhs == TYPE_UNDEFINED || rhs == TYPE_UNDEFINED) return 1;
    if (lhs == rhs) return 1;
    if (lhs == TYPE_REAL && rhs == TYPE_INTEGER) return 1;
    return 0;
}

static ExprAttr make_expr(DataType t, int is_const, int ival, double rval) {
    ExprAttr e;
    e.type = t;
    e.is_const = is_const;
    e.ival = ival;
    e.rval = rval;
    e.place[0] = '\0';
    return e;
}

static LValAttr check_lval(const char *name, int ndims, ExprAttr idx1, ExprAttr idx2) {
    LValAttr lv;
    strncpy(lv.name, name, sizeof(lv.name) - 1);
    lv.name[sizeof(lv.name) - 1] = '\0';
    lv.ndims = ndims;
    lv.sym = resolve_symbol(name);

    if (!lv.sym) {
        char msg[128];
        snprintf(msg, sizeof(msg), "undeclared identifier '%s'", name);
        semantic_error(msg);
        return lv;
    }

    if (ndims == 0) {
        if (lv.sym->kind == KIND_ARRAY || lv.sym->kind == KIND_MATRIX) {
            char msg[128];
            snprintf(msg, sizeof(msg), "'%s' requires indexing", name);
            semantic_error(msg);
        }
    } else if (ndims == 1) {
        if (lv.sym->kind != KIND_ARRAY) {
            char msg[128];
            snprintf(msg, sizeof(msg), "'%s' is not a 1D array", name);
            semantic_error(msg);
        } else {
            if (idx1.type != TYPE_UNDEFINED && idx1.type != TYPE_INTEGER) {
                semantic_error("array index must be INTEGER");
            }
            if (idx1.is_const && (idx1.ival < 0 || idx1.ival > lv.sym->dim1)) {
                semantic_error("array index out of bounds");
            }
        }
    } else if (ndims == 2) {
        if (lv.sym->kind != KIND_MATRIX) {
            char msg[128];
            snprintf(msg, sizeof(msg), "'%s' is not a 2D matrix", name);
            semantic_error(msg);
        } else {
            if ((idx1.type != TYPE_UNDEFINED && idx1.type != TYPE_INTEGER) ||
                (idx2.type != TYPE_UNDEFINED && idx2.type != TYPE_INTEGER)) {
                semantic_error("matrix indices must be INTEGER");
            }
            if ((idx1.is_const && (idx1.ival < 0 || idx1.ival > lv.sym->dim1)) ||
                (idx2.is_const && (idx2.ival < 0 || idx2.ival > lv.sym->dim2))) {
                semantic_error("matrix index out of bounds");
            }
        }
    }

    return lv;
}
}

%union {
    char str[128];
    int ival;
    double rval;
    DataType dtype;
    ExprAttr expr;
    LValAttr lval;
}

%token TOK_PROGRAM TOK_END TOK_ROUTINE TOK_ENDR TOK_DIMENSION
%token TOK_INTEGER TOK_REAL TOK_LOGICAL TOK_CHARACTER
%token TOK_READ TOK_WRITE TOK_IF TOK_THEN TOK_ELSE TOK_ENDIF
%token TOK_DOWHILE TOK_ENDDO TOK_CALL TOK_EQUIVALENCE
%token <str> TOK_TRUE TOK_FALSE
%token TOK_OR TOK_AND TOK_GT TOK_GE TOK_EQ TOK_NE TOK_LE TOK_LT
%token TOK_PLUS TOK_MINUS TOK_MUL TOK_DIV TOK_ASSIGN
%token TOK_SEMI TOK_COMMA TOK_LPAREN TOK_RPAREN
%token <str> TOK_IDF TOK_STR_CONST
%token <ival> TOK_INT_CONST
%token <rval> TOK_REAL_CONST

%type <dtype> type_spec
%type <expr> expr
%type <lval> lvalue

%left TOK_OR
%left TOK_AND
%left TOK_GT TOK_GE TOK_EQ TOK_NE TOK_LE TOK_LT
%left TOK_PLUS TOK_MINUS
%left TOK_MUL TOK_DIV
%right UMINUS

%start program_unit

%%

program_unit
    : routine_list main_program
    ;

routine_list
    : /* empty */
    | routine_list routine
    ;

routine
    : type_spec TOK_ROUTINE TOK_IDF {
        declare_symbol($3, KIND_ROUTINE, $1, 1, 0, 0, "GLOBAL");
        register_routine($3);
        strncpy(current_scope, $3, sizeof(current_scope) - 1);
        current_scope[sizeof(current_scope) - 1] = '\0';
    } TOK_LPAREN opt_param_list TOK_RPAREN decl_list routine_stmts TOK_ENDR opt_semi {
        strcpy(current_scope, "GLOBAL");
    }
    ;

main_program
    : TOK_PROGRAM TOK_IDF {
        declare_symbol($2, KIND_PROGRAM, TYPE_UNDEFINED, 1, 0, 0, "GLOBAL");
        strncpy(current_scope, $2, sizeof(current_scope) - 1);
        current_scope[sizeof(current_scope) - 1] = '\0';
    } decl_list stmt_list TOK_END opt_semi {
        strcpy(current_scope, "GLOBAL");
    }
    ;

type_spec
    : TOK_INTEGER   { $$ = TYPE_INTEGER; current_decl_type = TYPE_INTEGER; }
    | TOK_REAL      { $$ = TYPE_REAL; current_decl_type = TYPE_REAL; }
    | TOK_LOGICAL   { $$ = TYPE_LOGICAL; current_decl_type = TYPE_LOGICAL; }
    | TOK_CHARACTER { $$ = TYPE_CHARACTER; current_decl_type = TYPE_CHARACTER; }
    ;

opt_param_list
    : /* empty */
    | param_list
    ;

param_list
    : TOK_IDF {
        declare_symbol($1, KIND_VAR, TYPE_UNDEFINED, 1, 0, 0, current_scope);
        inc_current_routine_params();
    }
    | param_list TOK_COMMA TOK_IDF {
        declare_symbol($3, KIND_VAR, TYPE_UNDEFINED, 1, 0, 0, current_scope);
        inc_current_routine_params();
    }
    ;

decl_list
    : /* empty */
    | decl_list declaration
    ;

declaration
    : type_spec var_decl_list TOK_SEMI
    ;

var_decl_list
    : var_decl
    | var_decl_list TOK_COMMA var_decl
    ;

var_decl
    : TOK_IDF {
        declare_symbol($1, KIND_VAR, current_decl_type, 1, 0, 0, current_scope);
    }
    | TOK_IDF TOK_MUL TOK_INT_CONST {
        if (current_decl_type != TYPE_CHARACTER) {
            semantic_error("size specifier '*N' is only valid for CHARACTER type");
        }
        if ($3 <= 0) {
            semantic_error("CHARACTER size must be positive");
        }
        declare_symbol($1, KIND_VAR, current_decl_type, $3, 0, 0, current_scope);
    }
    | TOK_IDF TOK_DIMENSION TOK_LPAREN TOK_INT_CONST TOK_RPAREN {
        if ($4 <= 0) {
            semantic_error("array dimension must be positive");
        }
        declare_symbol($1, KIND_ARRAY, current_decl_type, 1, $4, 0, current_scope);
    }
    | TOK_IDF TOK_DIMENSION TOK_LPAREN TOK_INT_CONST TOK_COMMA TOK_INT_CONST TOK_RPAREN {
        if ($4 <= 0 || $6 <= 0) {
            semantic_error("matrix dimensions must be positive");
        }
        declare_symbol($1, KIND_MATRIX, current_decl_type, 1, $4, $6, current_scope);
    }
    ;

routine_stmts
    : /* empty */
    | routine_stmts_nonempty
    ;

routine_stmts_nonempty
    : stmt
    | lvalue TOK_ASSIGN expr {
        if ($1.sym) {
            if (strcmp($1.name, current_scope) != 0) {
                semantic_error("routine return statement must assign to routine name");
            }
            Symbol *fn = symtab_lookup(current_scope, "GLOBAL");
            if (fn && !types_compatible_assign(fn->type, $3.type)) {
                semantic_error("incompatible return value type");
            }
        }
    }
    | stmt routine_stmts_nonempty
    ;

stmt_list
    : /* empty */
    | stmt_list stmt
    ;

stmt
    : assign_stmt
    | call_stmt
    | read_stmt
    | write_stmt
    | if_stmt
    | dowhile_stmt
    | equiv_stmt
    ;

assign_stmt
    : lvalue TOK_ASSIGN expr TOK_SEMI {
        if ($1.sym) {
            DataType lhs_type = $1.sym->type;
            if (strcmp($1.name, current_scope) == 0) {
                Symbol *fn = symtab_lookup(current_scope, "GLOBAL");
                if (fn) lhs_type = fn->type;
            }
            if (!types_compatible_assign(lhs_type, $3.type)) {
                semantic_error("type mismatch in assignment");
            }
            $1.sym->is_initialized = 1;
        }
    }
    ;

call_stmt
    : lvalue TOK_ASSIGN TOK_CALL TOK_IDF TOK_LPAREN {
        current_arg_count = 0;
    } opt_arg_list TOK_RPAREN TOK_SEMI {
        Symbol *fn = symtab_lookup($4, "GLOBAL");
        if (!fn || fn->kind != KIND_ROUTINE) {
            char msg[128];
            snprintf(msg, sizeof(msg), "'%s' is not a declared routine", $4);
            semantic_error(msg);
        } else {
            int expected = get_routine_param_count($4);
            if (expected >= 0 && current_arg_count != expected) {
                char msg[128];
                snprintf(msg, sizeof(msg), "routine '%s' expects %d argument(s), got %d",
                         $4, expected, current_arg_count);
                semantic_error(msg);
            }
            if ($1.sym && !types_compatible_assign($1.sym->type, fn->type)) {
                semantic_error("type mismatch in CALL return assignment");
            }
        }
        if ($1.sym) {
            $1.sym->is_initialized = 1;
        }
    }
    ;

opt_arg_list
    : /* empty */
    | arg_list
    ;

arg_list
    : expr { current_arg_count++; }
    | arg_list TOK_COMMA expr { current_arg_count++; }
    ;

read_stmt
    : TOK_READ TOK_LPAREN lvalue TOK_RPAREN TOK_SEMI {
        if ($3.sym) {
            $3.sym->is_initialized = 1;
        }
    }
    ;

write_stmt
    : TOK_WRITE TOK_LPAREN write_list TOK_RPAREN TOK_SEMI
    ;

write_list
    : expr
    | write_list TOK_COMMA expr
    ;

if_stmt
    : TOK_IF TOK_LPAREN expr TOK_RPAREN TOK_THEN stmt_list TOK_ENDIF opt_semi {
        if ($3.type != TYPE_UNDEFINED && $3.type != TYPE_LOGICAL) {
            semantic_error("IF condition must be LOGICAL");
        }
    }
    | TOK_IF TOK_LPAREN expr TOK_RPAREN TOK_THEN stmt_list TOK_ELSE stmt_list TOK_ENDIF opt_semi {
        if ($3.type != TYPE_UNDEFINED && $3.type != TYPE_LOGICAL) {
            semantic_error("IF condition must be LOGICAL");
        }
    }
    ;

dowhile_stmt
    : TOK_DOWHILE TOK_LPAREN expr TOK_RPAREN stmt_list TOK_ENDDO opt_semi {
        if ($3.type != TYPE_UNDEFINED && $3.type != TYPE_LOGICAL) {
            semantic_error("DOWHILE condition must be LOGICAL");
        }
    }
    ;

equiv_stmt
    : TOK_EQUIVALENCE equiv_group_list TOK_SEMI
    ;

equiv_group_list
    : equiv_group
    | equiv_group_list TOK_COMMA equiv_group
    ;

equiv_group
    : TOK_LPAREN { equiv_group_addr = -1; } equiv_lval_list TOK_RPAREN
    ;

equiv_lval_list
    : lvalue {
        if ($1.sym) {
            equiv_group_addr = $1.sym->address;
        }
    }
    | equiv_lval_list TOK_COMMA lvalue {
        if ($3.sym && equiv_group_addr >= 0) {
            symtab_set_address($3.sym, equiv_group_addr);
        }
    }
    ;

opt_semi
    : /* empty */
    | TOK_SEMI
    ;

lvalue
    : TOK_IDF {
        $$ = check_lval($1, 0, make_expr(TYPE_UNDEFINED, 0, 0, 0.0),
                               make_expr(TYPE_UNDEFINED, 0, 0, 0.0));
    }
    | TOK_IDF TOK_LPAREN expr TOK_RPAREN {
        $$ = check_lval($1, 1, $3, make_expr(TYPE_UNDEFINED, 0, 0, 0.0));
    }
    | TOK_IDF TOK_LPAREN expr TOK_COMMA expr TOK_RPAREN {
        $$ = check_lval($1, 2, $3, $5);
    }
    ;

expr
    : expr TOK_OR expr {
        if (($1.type != TYPE_UNDEFINED && $1.type != TYPE_LOGICAL) ||
            ($3.type != TYPE_UNDEFINED && $3.type != TYPE_LOGICAL)) {
            semantic_error("operands of '.OR.' must be LOGICAL");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_AND expr {
        if (($1.type != TYPE_UNDEFINED && $1.type != TYPE_LOGICAL) ||
            ($3.type != TYPE_UNDEFINED && $3.type != TYPE_LOGICAL)) {
            semantic_error("operands of '.AND.' must be LOGICAL");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_GT expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '.GT.' must be numeric");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_GE expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '.GE.' must be numeric");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_LT expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '.LT.' must be numeric");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_LE expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '.LE.' must be numeric");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_EQ expr {
        if ($1.type != TYPE_UNDEFINED && $3.type != TYPE_UNDEFINED &&
            !(is_numeric($1.type) && is_numeric($3.type)) &&
            $1.type != $3.type) {
            semantic_error("incompatible operand types for '.EQ.'");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_NE expr {
        if ($1.type != TYPE_UNDEFINED && $3.type != TYPE_UNDEFINED &&
            !(is_numeric($1.type) && is_numeric($3.type)) &&
            $1.type != $3.type) {
            semantic_error("incompatible operand types for '.NE.'");
        }
        $$ = make_expr(TYPE_LOGICAL, 0, 0, 0.0);
    }
    | expr TOK_PLUS expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '+' must be numeric");
            $$ = make_expr(TYPE_UNDEFINED, 0, 0, 0.0);
        } else {
            DataType res = ($1.type == TYPE_REAL || $3.type == TYPE_REAL) ? TYPE_REAL : TYPE_INTEGER;
            $$ = make_expr(res, 0, 0, 0.0);
        }
    }
    | expr TOK_MINUS expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '-' must be numeric");
            $$ = make_expr(TYPE_UNDEFINED, 0, 0, 0.0);
        } else {
            DataType res = ($1.type == TYPE_REAL || $3.type == TYPE_REAL) ? TYPE_REAL : TYPE_INTEGER;
            $$ = make_expr(res, 0, 0, 0.0);
        }
    }
    | expr TOK_MUL expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '*' must be numeric");
            $$ = make_expr(TYPE_UNDEFINED, 0, 0, 0.0);
        } else {
            DataType res = ($1.type == TYPE_REAL || $3.type == TYPE_REAL) ? TYPE_REAL : TYPE_INTEGER;
            $$ = make_expr(res, 0, 0, 0.0);
        }
    }
    | expr TOK_DIV expr {
        if (($1.type != TYPE_UNDEFINED && !is_numeric($1.type)) ||
            ($3.type != TYPE_UNDEFINED && !is_numeric($3.type))) {
            semantic_error("operands of '/' must be numeric");
            $$ = make_expr(TYPE_UNDEFINED, 0, 0, 0.0);
        } else {
            if ($3.is_const && (($3.type == TYPE_INTEGER && $3.ival == 0) ||
                                ($3.type == TYPE_REAL && $3.rval == 0.0))) {
                semantic_error("division by zero");
            }
            DataType res = ($1.type == TYPE_REAL || $3.type == TYPE_REAL) ? TYPE_REAL : TYPE_INTEGER;
            $$ = make_expr(res, 0, 0, 0.0);
        }
    }
    | TOK_MINUS expr %prec UMINUS {
        if ($2.type != TYPE_UNDEFINED && !is_numeric($2.type)) {
            semantic_error("unary '-' requires numeric operand");
        }
        $$ = make_expr($2.type, $2.is_const, -$2.ival, -$2.rval);
    }
    | TOK_LPAREN expr TOK_RPAREN {
        $$ = $2;
    }
    | lvalue {
        DataType t = $1.sym ? $1.sym->type : TYPE_UNDEFINED;
        $$ = make_expr(t, 0, 0, 0.0);
    }
    | TOK_INT_CONST {
        if ($1 > 32767) {
            semantic_error("integer constant exceeds 32767");
        }
        $$ = make_expr(TYPE_INTEGER, 1, $1, (double)$1);
    }
    | TOK_REAL_CONST {
        $$ = make_expr(TYPE_REAL, 1, 0, $1);
    }
    | TOK_STR_CONST {
        $$ = make_expr(TYPE_CHARACTER, 1, 0, 0.0);
    }
    | TOK_TRUE {
        $$ = make_expr(TYPE_LOGICAL, 1, 1, 0.0);
    }
    | TOK_FALSE {
        $$ = make_expr(TYPE_LOGICAL, 1, 0, 0.0);
    }
    ;

%%

void yyerror(const char *s) {
    fprintf(stderr, "File \"%s\", line %d, character %d: %s\n",
            current_file, line_num, col_num, s);
    error_count++;
}

int main(int argc, char **argv) {
    if (argc > 1) {
        current_file = argv[1];
        yyin = fopen(current_file, "r");
        if (!yyin) {
            perror(current_file);
            return EXIT_FAILURE;
        }
    }

    symtab_init();
    yyparse();

    if (error_count == 0) {
        printf("Compilation successful: 0 errors.\n");
    } else {
        printf("Compilation failed with %d error(s).\n", error_count);
    }

    symtab_print();
    symtab_free();

    if (argc > 1 && yyin) {
        fclose(yyin);
    }
    return (error_count == 0) ? EXIT_SUCCESS : EXIT_FAILURE;
}