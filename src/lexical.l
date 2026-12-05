%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "symtab.h"

int line_num = 1;
int col_num = 1;
const char *current_file = "stdin";

#ifdef STANDALONE_LEXER
typedef union {
    char str[128];
    int ival;
    double rval;
} YYSTYPE;

YYSTYPE yylval;

enum {
    TOK_PROGRAM = 258,
    TOK_END,
    TOK_ROUTINE,
    TOK_ENDR,
    TOK_DIMENSION,
    TOK_INTEGER,
    TOK_REAL,
    TOK_LOGICAL,
    TOK_CHARACTER,
    TOK_READ,
    TOK_WRITE,
    TOK_IF,
    TOK_THEN,
    TOK_ELSE,
    TOK_ENDIF,
    TOK_DOWHILE,
    TOK_ENDDO,
    TOK_CALL,
    TOK_EQUIVALENCE,
    TOK_TRUE,
    TOK_FALSE,
    TOK_OR,
    TOK_AND,
    TOK_GT,
    TOK_GE,
    TOK_EQ,
    TOK_NE,
    TOK_LE,
    TOK_LT,
    TOK_PLUS,
    TOK_MINUS,
    TOK_MUL,
    TOK_DIV,
    TOK_ASSIGN,
    TOK_SEMI,
    TOK_COMMA,
    TOK_LPAREN,
    TOK_RPAREN,
    TOK_IDF,
    TOK_INT_CONST,
    TOK_REAL_CONST,
    TOK_STR_CONST
};
#else
#include "parser.tab.h"
#endif

static void lexical_error(const char *msg, int col) {
    fprintf(stderr, "File \"%s\", line %d, character %d: lexical error (%s)\n",
            current_file, line_num, col, msg);
}

static void copy_token_str(char *dest, const char *src, size_t max_len) {
    strncpy(dest, src, max_len - 1);
    dest[max_len - 1] = '\0';
}
%}

%option noyywrap nounput noinput
%x COMMENT

DIGIT       [0-9]
LETTER      [a-zA-Z]
IDF         {LETTER}({LETTER}|{DIGIT})*
INT_CONST   {DIGIT}+
REAL_CONST  {DIGIT}+\.{DIGIT}+
STR_CONST   \"[^\n"]*\"

%%

"%"             { BEGIN(COMMENT); col_num += yyleng; }
<COMMENT>";"    { BEGIN(INITIAL); col_num += yyleng; }
<COMMENT>\r     { }
<COMMENT>\n     { line_num++; col_num = 1; }
<COMMENT>.      { col_num++; }
<COMMENT><<EOF>> {
    lexical_error("unterminated comment", col_num);
    BEGIN(INITIAL);
    return 0;
}

"PROGRAM"       { col_num += yyleng; return TOK_PROGRAM; }
"END"           { col_num += yyleng; return TOK_END; }
"ROUTINE"       { col_num += yyleng; return TOK_ROUTINE; }
"ENDR"          { col_num += yyleng; return TOK_ENDR; }
"DIMENSION"     { col_num += yyleng; return TOK_DIMENSION; }
"INTEGER"       { col_num += yyleng; return TOK_INTEGER; }
"REAL"          { col_num += yyleng; return TOK_REAL; }
"LOGICAL"       { col_num += yyleng; return TOK_LOGICAL; }
"CHARACTER"     { col_num += yyleng; return TOK_CHARACTER; }
"READ"          { col_num += yyleng; return TOK_READ; }
"WRITE"         { col_num += yyleng; return TOK_WRITE; }
"IF"            { col_num += yyleng; return TOK_IF; }
"THEN"          { col_num += yyleng; return TOK_THEN; }
"ELSE"          { col_num += yyleng; return TOK_ELSE; }
"ENDIF"         { col_num += yyleng; return TOK_ENDIF; }
"DOWHILE"       { col_num += yyleng; return TOK_DOWHILE; }
"ENDDO"         { col_num += yyleng; return TOK_ENDDO; }
"CALL"          { col_num += yyleng; return TOK_CALL; }
"EQUIVALENCE"   { col_num += yyleng; return TOK_EQUIVALENCE; }

"TRUE" {
    col_num += yyleng;
    copy_token_str(yylval.str, yytext, sizeof(yylval.str));
    symtab_insert_if_absent(yytext, KIND_CONST, TYPE_LOGICAL, yytext, "GLOBAL");
    return TOK_TRUE;
}

"FALSE" {
    col_num += yyleng;
    copy_token_str(yylval.str, yytext, sizeof(yylval.str));
    symtab_insert_if_absent(yytext, KIND_CONST, TYPE_LOGICAL, yytext, "GLOBAL");
    return TOK_FALSE;
}

".OR."          { col_num += yyleng; return TOK_OR; }
".AND."         { col_num += yyleng; return TOK_AND; }
".GT."          { col_num += yyleng; return TOK_GT; }
".GE."          { col_num += yyleng; return TOK_GE; }
".EQ."          { col_num += yyleng; return TOK_EQ; }
".NE."          { col_num += yyleng; return TOK_NE; }
".LE."          { col_num += yyleng; return TOK_LE; }
".LT."          { col_num += yyleng; return TOK_LT; }

"+"             { col_num += yyleng; return TOK_PLUS; }
"-"             { col_num += yyleng; return TOK_MINUS; }
"*"             { col_num += yyleng; return TOK_MUL; }
"/"             { col_num += yyleng; return TOK_DIV; }
"="             { col_num += yyleng; return TOK_ASSIGN; }
";"             { col_num += yyleng; return TOK_SEMI; }
","             { col_num += yyleng; return TOK_COMMA; }
"("             { col_num += yyleng; return TOK_LPAREN; }
")"             { col_num += yyleng; return TOK_RPAREN; }

{REAL_CONST} {
    col_num += yyleng;
    yylval.rval = atof(yytext);
    symtab_insert_if_absent(yytext, KIND_CONST, TYPE_REAL, yytext, "GLOBAL");
    return TOK_REAL_CONST;
}

{INT_CONST} {
    long val = strtol(yytext, NULL, 10);
    if (val > 32768) {
        lexical_error("integer constant out of range", col_num);
    }
    col_num += yyleng;
    yylval.ival = (int)val;
    symtab_insert_if_absent(yytext, KIND_CONST, TYPE_INTEGER, yytext, "GLOBAL");
    return TOK_INT_CONST;
}

{STR_CONST} {
    size_t len = (size_t)yyleng - 2;
    if (len >= sizeof(yylval.str)) {
        len = sizeof(yylval.str) - 1;
    }
    memcpy(yylval.str, yytext + 1, len);
    yylval.str[len] = '\0';
    col_num += yyleng;
    symtab_insert_if_absent(yylval.str, KIND_CONST, TYPE_CHARACTER, yylval.str, "GLOBAL");
    return TOK_STR_CONST;
}

\"[^\n"]* {
    lexical_error("unterminated string literal", col_num);
    col_num += yyleng;
}

{IDF} {
    if (yyleng > 10) {
        fprintf(stderr, "File \"%s\", line %d, character %d: warning: identifier '%s' exceeds 10 characters\n",
                current_file, line_num, col_num, yytext);
    }
    col_num += yyleng;
    copy_token_str(yylval.str, yytext, sizeof(yylval.str));
    if (symtab_lookup_global(yytext) == NULL) {
        symtab_insert(yytext, KIND_IDF, TYPE_UNDEFINED, "", 1, 0, 0, "GLOBAL");
    }
    return TOK_IDF;
}

[ \t]+          { col_num += yyleng; }
\r              { }
\n              { line_num++; col_num = 1; }

. {
    char msg[64];
    snprintf(msg, sizeof(msg), "unexpected character '%c'", yytext[0]);
    lexical_error(msg, col_num);
    col_num += yyleng;
}

%%

#ifdef STANDALONE_LEXER
static const char *token_name(int tok) {
    switch (tok) {
        case TOK_PROGRAM:     return "TOK_PROGRAM";
        case TOK_END:         return "TOK_END";
        case TOK_ROUTINE:     return "TOK_ROUTINE";
        case TOK_ENDR:        return "TOK_ENDR";
        case TOK_DIMENSION:   return "TOK_DIMENSION";
        case TOK_INTEGER:     return "TOK_INTEGER";
        case TOK_REAL:        return "TOK_REAL";
        case TOK_LOGICAL:     return "TOK_LOGICAL";
        case TOK_CHARACTER:   return "TOK_CHARACTER";
        case TOK_READ:        return "TOK_READ";
        case TOK_WRITE:       return "TOK_WRITE";
        case TOK_IF:          return "TOK_IF";
        case TOK_THEN:        return "TOK_THEN";
        case TOK_ELSE:        return "TOK_ELSE";
        case TOK_ENDIF:       return "TOK_ENDIF";
        case TOK_DOWHILE:     return "TOK_DOWHILE";
        case TOK_ENDDO:       return "TOK_ENDDO";
        case TOK_CALL:        return "TOK_CALL";
        case TOK_EQUIVALENCE: return "TOK_EQUIVALENCE";
        case TOK_TRUE:        return "TOK_TRUE";
        case TOK_FALSE:       return "TOK_FALSE";
        case TOK_OR:          return "TOK_OR";
        case TOK_AND:         return "TOK_AND";
        case TOK_GT:          return "TOK_GT";
        case TOK_GE:          return "TOK_GE";
        case TOK_EQ:          return "TOK_EQ";
        case TOK_NE:          return "TOK_NE";
        case TOK_LE:          return "TOK_LE";
        case TOK_LT:          return "TOK_LT";
        case TOK_PLUS:        return "TOK_PLUS";
        case TOK_MINUS:       return "TOK_MINUS";
        case TOK_MUL:         return "TOK_MUL";
        case TOK_DIV:         return "TOK_DIV";
        case TOK_ASSIGN:      return "TOK_ASSIGN";
        case TOK_SEMI:        return "TOK_SEMI";
        case TOK_COMMA:       return "TOK_COMMA";
        case TOK_LPAREN:      return "TOK_LPAREN";
        case TOK_RPAREN:      return "TOK_RPAREN";
        case TOK_IDF:         return "TOK_IDF";
        case TOK_INT_CONST:   return "TOK_INT_CONST";
        case TOK_REAL_CONST:  return "TOK_REAL_CONST";
        case TOK_STR_CONST:   return "TOK_STR_CONST";
        default:              return "UNKNOWN";
    }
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

    int tok;
    while ((tok = yylex()) != 0) {
        printf("[line %-2d] %-16s (%s)\n", line_num, token_name(tok), yytext);
    }

    symtab_print();
    symtab_free();

    if (argc > 1 && yyin) {
        fclose(yyin);
    }
    return 0;
}
#endif