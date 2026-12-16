/* Count the lines, words and characters of the standard input. */

main() {
	auto c, nl, nw, nc, inword;

	nl = nw = nc = inword = 0;
	while((c = getchar()) > 0) {
		nc++;
		if(c == '*n')
			nl++;
		if(c == ' ' | c == '*n' | c == '*t')
			inword = 0;
		else if(!inword) {
			inword = 1;
			nw++;
		}
	}
	printf("%d %d %d*n", nl, nw, nc);
}
