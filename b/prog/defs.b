#define NOTHING
/* The preprocessor: names, names in names, an included file,
   conditions, and what must be left alone. */
#include "prog/defs.h"
#ifdef SIZE
#define PRINT printf
#endif
#ifndef SIZE
#define PRINT nothing
#endif

main() {
	auto v SIZE, i;

	i = 0;
	while(i <= LAST) {
		v[i] = i*i;	/* SIZE in a comment */
		i++;
	}
	PRINT(GREETING, SIZE);
	PRINT("SIZE and 'LAST' stay as they are in a string: %d*n", v[LAST]);
#ifdef vax
	PRINT("on a vax*n");
#endif
}
