/* Eight queens: how many ways are there? */

n 8;
col[8];
up[15];
down[15];
count;

main() {
	extrn count, n;

	place(0);
	printf("%d queens: %d solutions*n", n, count);
}

place(r) {
	extrn n, col, up, down, count;
	auto c;

	if(r == n) {
		count++;
		return;
	}
	c = 0;
	while(c < n) {
		if(!col[c] & !up[r+c] & !down[r-c+n-1]) {
			col[c] = up[r+c] = down[r-c+n-1] = 1;
			place(r+1);
			col[c] = up[r+c] = down[r-c+n-1] = 0;
		}
		c++;
	}
}
