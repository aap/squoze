# its: a few of ITS's calls, and the original STINK

`uuo.midas` does a handful of ITS system calls with the garden's own, for a
program written for ITS. It is loaded into the program's core at 700000, the
way `tops10/uuo.midas` is:

    run10 -p its/uuo.bin prog.bin

It knows what one program needs and no more: `.IOT`, `.OPEN`, `.CLOSE`,
`.STATUS`, `.SLEEP`, `.RESET`, `.CBLK`, `.VALUE`, `.SUSET`, `.FDELE`.
TTY is the terminal. Any other device is the current directory: `FOO BAR` is
the file `foo.bar`, whatever the sname. Files of words are twelve octal digits
to a line. Anything else stops with `?ITS CALL NOT DONE` and the call.

That program is `stink.bin`: STINK 121T, the loader `MUDSYS;TS STINK` of the
public ITS, assembled on ITS from `sysen2/stink.121t` and not changed.

    its/stink                    type commands at it, as on ITS
    its/stink OUT IN ...         load the INs in order, dump OUT

With it the programs in aap's `nts` repository link here to what they link to
on ITS: LISP, TECO and MIDAS X35 word for word, including the words the
loader itself leaves in locations 0 and 20.

`midas/stink.b` is the garden's own loader for the same format. It needs no
package, and it is a description of the format that can be read.
