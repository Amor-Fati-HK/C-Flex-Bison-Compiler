CC      = gcc
CFLAGS  = -Wall -Wextra -Isrc -I.
FLEX    = flex
BISON   = bison

TARGET  = compiler

all: $(TARGET)

parser.tab.c parser.tab.h: src/parser.y
	$(BISON) -d -o parser.tab.c src/parser.y

lex.yy.c: src/lexical.l parser.tab.h
	$(FLEX) -o lex.yy.c src/lexical.l

$(TARGET): parser.tab.c lex.yy.c src/symtab.c src/symtab.h
	$(CC) $(CFLAGS) parser.tab.c lex.yy.c src/symtab.c -o $(TARGET)

test: $(TARGET)
	./$(TARGET) tests/valid_program.txt

clean:
	rm -f $(TARGET) lex.yy.c parser.tab.c parser.tab.h parser.output