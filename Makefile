CC      = gcc
CFLAGS  = -Wall -Wextra
FLEX    = flex
BISON   = bison

TARGET  = compiler

all: $(TARGET)

parser.tab.c parser.tab.h: parser.y
	$(BISON) -d parser.y

lex.yy.c: lexical.l parser.tab.h
	$(FLEX) lexical.l

$(TARGET): parser.tab.c lex.yy.c symtab.c
	$(CC) $(CFLAGS) parser.tab.c lex.yy.c symtab.c -o $(TARGET)

clean:
	rm -f $(TARGET) lex.yy.c parser.tab.c parser.tab.h parser.output test_lexer test_symtab