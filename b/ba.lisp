;;;; The B assembler in Lisp: reads the compiler's intermediate code
;;;; (.i) and returns the forms link.lisp assembles.
;;;;
;;;; This is ba.b again, tree for tree.  With *native* off it writes
;;;; the same threaded code (ba-file's result equals what reading
;;;; ba.b's output gives).  With it on, statements are compiled to
;;;; PDP-10 instructions where the generator below knows how, and to
;;;; threaded code where it doesn't; the two mix freely because the
;;;; stack frame is the same and threaded code is instructions too.
;;;;
;;;; Tree nodes:  (c n) constant   (a n) automatic   (i n) internal
;;;;   (x name) external   (s word ...) string   (u n e) unary
;;;;   (b n l r) binary   (? label c a b)   (call f arg ...)

(defvar *in*)
(defvar *out*)            ; forms, reversed
(defvar *drop*)
(defvar *setstk*)
(defvar *stklvl*)
(defvar *ilbl*)
(defvar *loc*)

(defun sym (fmt &rest args)
  (intern (apply #'format nil fmt args) :cl-user))

(defun emit (form) (push form *out*))

(defun getw ()
  "An octal number, ended by a space."
  (let ((w 0) (neg nil))
    (loop for c = (read-char *in*) until (char= c #\Space)
          do (if (char= c #\-) (setf neg t) (setf w (+ (* w 8) (digit-char-p c)))))
    (if neg (- w) w)))

(defun readsym ()
  (sym "_~A" (coerce (loop for c = (read-char *in*) until (char= c #\Space) collect c)
                     'string)))

(defun readstring ()
  "Characters as o<n> entries up to >, packed five to a word."
  (let ((words '()) (a 0) (i 0))
    (loop for c = (read-char *in*) until (char= c #\>)
          do (when (char= c #\o)
               (setf a (logior (ash a 7) (getw)))
               (when (= (incf i) 5)
                 (push (ash a 1) words)
                 (setf a 0 i 0))))
    (push (ash (ash a (* 7 (- 5 i))) 1) words)
    (mapcar #'lap:word36 (nreverse words))))

(defun signed36 (w) (if (logbitp 35 w) (- w (ash 1 36)) w))

(defun build-unary (n e)
  (cond ((and (= n 1) (eq (first e) 'u) (= (second e) 3)) (third e))    ; &*x
        ((and (= n 3) (eq (first e) 'u) (= (second e) 1)) (third e))    ; *&x
        (t (list 'u n e))))

;;; Code for a tree

(defun leaf (lv o)
  (prog1 (sym "~:[~;I~]~:[~;V~]~A" *drop* lv o)
    (setf *drop* nil)))

(defun cexpr (x lv)
  (when *setstk*
    (emit `(op2 s ,*stklvl*))
    (setf *setstk* nil *drop* nil))
  (ecase (first x)
    (c (emit `(op2 ,(leaf lv 'c) ,(second x))))
    (a (emit `(op2 ,(leaf lv 'a) ,(second x))))
    (i (emit `(op2 ,(leaf lv 'x) (+ ,(sym "LL~O" *ilbl*) ,(second x)))))
    (x (emit `(op2 ,(leaf lv 'x) ,(second x))))
    (s (let ((l (sym "LL~O" *loc*)))
         (incf *loc*)
         (emit `(op2 ,(leaf t 'x) (+ here 3)))
         (emit `(op2 t ,l))
         (dolist (w (rest x)) (emit (signed36 w)))
         (emit l)))
    (u (let ((n (second x)) (p (third x)))
         (cond ((and (= n 3) lv) (cexpr p nil))
               ((and (= n 3) (eq (first p) 'b) (= (second p) #o14))
                (cexpr (third p) nil)
                (cexpr (fourth p) nil)
                (emit '(op n4)))
               ((= n 1) (cexpr p t))
               (t (cexpr p (<= 5 n 8))
                  (emit `(op ,(sym "U~O" n)))))))
    (b (let ((n (second x)))
         (cexpr (third x) (or (= n 1) (>= n #o100)))
         (cexpr (fourth x) nil)
         (emit `(op ,(sym "B~O" n)))))
    (? (destructuring-bind (l c a b) (rest x)
         (cexpr c nil)
         (setf *drop* t)
         (emit `(op2 f ,(sym "L~O" l)))
         (cexpr a nil)
         (setf *drop* t)
         (emit `(op2 t ,(sym "L~O" (1+ l))))
         (emit (sym "L~O" l))
         (cexpr b nil)
         (emit (sym "L~O" (1+ l)))))
    (call (cexpr (second x) nil)
          (cond ((null (cddr x)) (emit '(op n1)))
                (t (emit '(op n2))
                   (dolist (arg (cddr x)) (cexpr arg nil))
                   (emit '(op n3)))))))

;;; Native code
;;;
;;; The frame stays what the interpreter makes it: 0(dp) the caller's
;;; dp, 1(dp) the return address, then arguments and automatics, n(dp)
;;; for (a n).  A value is computed into an accumulator R, with R+1 and
;;; up free to use; a statement's value ends up in 1.  TOP is the last
;;; frame slot in use: slots above it hold values across calls and are
;;; where the next frame is built.  Calls and returns go through the
;;; interpreter's own N1 and N7, so native and threaded functions call
;;; each other.  The ideas (classify the operand, pick the instruction)
;;; are from a table-driven generator after dmr's, boiled down.

(defvar *native* nil)
(defvar *pool* '())       ; (label word ...) to put out behind the function
(defvar *npool* 0)
(defconstant +maxreg+ 9)

(defun cant () (throw 'cant nil))
(defun reg (r) (if (> r +maxreg+) (cant) r))
(defun ins (op ac addr &optional (index 0)) (emit (list op ac addr index)))

(defun pool (words)
  (let ((l (sym "LLL~O" (incf *npool*))))
    (push (cons l words) *pool*)
    l))

(defun flush-pool ()
  (dolist (p (reverse *pool*))
    (emit (car p))
    (dolist (w (cdr p)) (emit (signed36 (lap:word36 w)))))
  (setf *pool* '()))

(defun has-call (x)
  (and (consp x) (or (eq (first x) 'call) (some #'has-call (rest x)))))
(defun simple-p (x) (member (first x) '(a x i)))
(defun small-p (x) (and (eq (first x) 'c) (<= 0 (second x) #o777777)))
(defun deref-p (x) (and (eq (first x) 'u) (= (second x) 3)))

;;; Operands are (address index), as the last two fields of an instruction.

(defun simple-operand (x)
  (ecase (first x)
    (a (list (second x) 'dp))
    (x (list (second x) 0))
    (i (list `(+ ,(sym "LL~O" *ilbl*) ,(second x)) 0))))

(defun address (p r top)
  "The word P points to; P+constant becomes an offset."
  (cond ((and (eq (first p) 'b) (= (second p) #o14) (small-p (fourth p)))
         (gen (third p) r top)
         (list (second (fourth p)) r))
        (t (gen p r top) (list 0 r))))

(defun lvalue (x r top)
  (cond ((simple-p x) (simple-operand x))
        ((deref-p x) (address (third x) r top))
        (t (cant))))

(defun operand (x r top)
  "The value of X as an operand, computing into R if it has to."
  (cond ((simple-p x) (simple-operand x))
        ((eq (first x) 'c) (list (pool (list (second x))) 0))
        ((deref-p x) (address (third x) r top))
        (t (gen x r top) (list r 0))))

(defun right-operand (x r top)
  "The right operand of something whose left operand is in R:
(:imm n) or an operand."
  (cond ((small-p x) (list :imm (second x)))
        ((has-call x)                   ; the call takes every accumulator
         (reg (1+ r))
         (ins 'movem r (1+ top) 'dp)
         (gen x r (1+ top))
         (ins 'move (1+ r) r)
         (ins 'move r (1+ top) 'dp)
         (list (1+ r) 0))
        (t (operand x (1+ r) top))))

(defun compare (n imm)
  "The instruction that skips when the comparison holds."
  (nth (- n 4) (if imm '(caie cain caile cail caige caig) '(came camn camle caml camge camg))))

(defun binop (n r opd)
  "R = R op OPD, as the interpreter's operator N does it."
  (let ((imm (eq (first opd) :imm)))
    (flet ((op (mem immediate)
             (if imm (ins immediate r (second opd)) (apply #'ins mem r opd))))
      (case n
        (2 (op 'ior 'iori))
        (3 (op 'and 'andi))
        (#o33 (op 'xor 'xori))
        ((4 5 6 7 8 9) (op (compare n nil) (compare n t)) (ins 'tdza r r) (ins 'movei r 1))
        (#o12 (cond (imm (ins 'ash r (- (second opd))))
                    (t (reg (1+ r)) (apply #'ins 'movn (1+ r) opd) (ins 'ash r 0 (1+ r)))))
        (#o13 (cond (imm (ins 'lsh r (second opd)))
                    (t (reg (1+ r)) (apply #'ins 'move (1+ r) opd) (ins 'lsh r 0 (1+ r)))))
        (#o14 (op 'add 'addi))
        (#o15 (op 'sub 'subi))
        (#o16 (reg (1+ r)) (op 'idiv 'idivi) (ins 'move r (1+ r)))
        (#o17 (emit '(jfcl #o10 (+ here 1)))    ; on overflow the sign is flipped
              (op 'imul 'imuli)
              (emit '(jfcl #o10 (+ here 2)))
              (emit '(caia 0 0))
              (ins 'tlc r #o400000))
        (#o20 (reg (1+ r)) (op 'idiv 'idivi))
        ;; floating point; the comparisons are the fixed ones
        ((#o21 #o22 #o23 #o24)
         (when imm (cant))
         (apply #'ins (nth (- n #o21) '(fadr fsbr fmpr fdvr)) r opd))
        ((#o25 #o26 #o27 #o30 #o31 #o32)
         (let ((n (- n #o21)))
           (op (compare n nil) (compare n t)) (ins 'tdza r r) (ins 'movei r 1)))
        (t (cant))))))

(defun gen-assign (l x r top)
  (cond ((simple-p l)
         (gen x r top)
         (apply #'ins 'movem r (simple-operand l)))
        ((has-call x)                   ; keep the pointer in the frame meanwhile
         (reg (1+ r))
         (destructuring-bind (offset p) (lvalue l r top)
           (ins 'movem p (1+ top) 'dp)
           (gen x r (1+ top))
           (ins 'move (1+ r) (1+ top) 'dp)
           (ins 'movem r offset (1+ r))))
        (t (let ((m (lvalue l r top)))
             (gen x (1+ r) top)
             (apply #'ins 'movem (1+ r) m)
             (ins 'move r (1+ r))))))

(defun gen-assign-op (n l x r top)
  (cond ((simple-p l)                   ; the right side first, then fetch
         (let ((m (simple-operand l))
               (opd (cond ((small-p x) (list :imm (second x)))
                          (t (gen x (1+ r) top) (list (1+ r) 0)))))
           (apply #'ins 'move r m)
           (binop n r opd)
           (apply #'ins 'movem r m)))
        ((has-call x) (cant))
        (t (let ((m (lvalue l r top)) (v (+ r 2)))
             (gen x (1+ r) top)
             (apply #'ins 'move v m)
             (binop n v (list (1+ r) 0))
             (apply #'ins 'movem v m)
             (ins 'move r v)))))

(defun jump-false (c label r top)
  (cond ((and (eq (first c) 'b) (<= 4 (second c) 9))
         (gen (third c) r top)
         (let ((opd (right-operand (fourth c) r top)))
           (if (eq (first opd) :imm)
               (ins (compare (second c) t) r (second opd))
               (apply #'ins (compare (second c) nil) r opd)))
         (emit `(jrst ,label)))
        ((and (eq (first c) 'u) (= (second c) 4))
         (gen (third c) r top)
         (ins 'jumpn r label))
        (t (gen c r top) (ins 'jumpe r label))))

(defun gen (x r top)
  "Code that leaves the value of X in accumulator R."
  (reg r)
  (ecase (first x)
    (c (let ((n (second x)))
         (cond ((<= 0 n #o777777) (ins 'movei r n))
               ((<= (- #o777777) n -1) (ins 'movni r (- n)))
               (t (ins 'move r (pool (list n)))))))
    ((a x i) (apply #'ins 'move r (simple-operand x)))
    (s (ins 'movei r (pool (rest x))))
    (u (let ((e (third x)))
         (ecase (second x)
           (1 (apply #'ins 'movei r (lvalue e r top)))
           (2 (gen e r top) (ins 'movn r r))
           (3 (apply #'ins 'move r (address e r top)))
           (4 (gen e r top) (ins 'skipn 0 r) (ins 'aosa 0 r) (ins 'setz r 0))
           (5 (apply #'ins 'aos r (lvalue e r top)))
           (6 (apply #'ins 'sos r (lvalue e r top)))
           ((7 8) (let ((m (lvalue e (1+ r) top)))
                    (apply #'ins 'move r m)
                    (apply #'ins (if (= (second x) 7) 'aos 'sos) 0 m)))
           ;; floating point: negate, fixed to floating, floating to fixed
           (9 (gen e r top) (ins 'movn r r))
           (10 (gen e r top) (reg (1+ r))
               (ins 'idivi r #o400) (ins 'skipe 0 r) (ins 'tlc r #o243000)
               (ins 'tlc (1+ r) #o233000) (ins 'fadr r (1+ r)))
           (11 (gen e r top) (reg (1+ r))
               (ins 'muli r #o400) (ins 'tsc r r) (ins 'ash (1+ r) #o-243 r)
               (ins 'move r (1+ r))))))
    (b (destructuring-bind (n l rhs) (rest x)
         (cond ((= n 1) (gen-assign l rhs r top))
               ((>= n #o100) (gen-assign-op (- n #o100) l rhs r top))
               (t (gen l r top)
                  (binop n r (right-operand rhs r top))))))
    (? (destructuring-bind (l c a b) (rest x)
         (jump-false c (sym "L~O" l) r top)
         (gen a r top)
         (emit `(jrst ,(sym "L~O" (1+ l))))
         (emit (sym "L~O" l))
         (gen b r top)
         (emit (sym "L~O" (1+ l)))))
    (call (let ((base (1+ top)))        ; the new frame: function, return, arguments
            (gen (second x) r top)
            (ins 'movem r base 'dp)
            (loop for arg in (cddr x) for slot from (+ base 2)
                  do (gen arg r (1- slot))
                     (ins 'movem r slot 'dp))
            (ins 'movei 'sp base 'dp)
            (emit '(jsp ip b.n1))
            (ins 'move r base 'dp)))))

(defun native-code (tree how arg)
  "The forms for a statement, or nil if it has to be threaded.  The value
is left in 1, where the interpreter's Z and N7 pick it up one instruction in."
  (let ((*out* '()) (pool *pool*))
    (cond ((catch 'cant
             (if (eq how :false)
                 (jump-false tree arg 1 *stklvl*)
                 (gen tree 1 *stklvl*))
             (case how
               (:switch (emit '(jsp ip (+ b.z 1))) (emit `(word ,arg)))
               (:return (emit '(jrst (+ b.n7 1))))
               (:goto (emit '(jrst 0 0 1))))
             t)
           (reverse *out*))
          (t (setf *pool* pool) nil))))

(defun statement (tree &optional how arg)
  (let ((code (and *native* (native-code tree how arg))))
    (cond (code (dolist (f code) (emit f)))
          (t (when *native* (setf *setstk* t))  ; native code doesn't keep sp
             (cexpr tree nil)
             (setf *drop* t)
             (ecase how
               ((nil))
               (:false (emit `(op2 f ,arg)))
               (:switch (emit `(op2 z ,arg)))
               (:return (emit '(op n7)))
               (:goto (emit '(op n6))))))))

;;; The intermediate code

(defun ba-stream (in)
  (let ((*in* in) (*out* '()) (*drop* nil) (*setstk* nil) (*stklvl* 0)
        (*ilbl* 0) (*loc* 1) (*pool* '()) (*npool* 0)
        (stack '()) (marks '())
        (pending nil))            ; a statement, until we see what wants its value
    (flet ((finish (&optional how arg)
             (cond (pending (statement (shiftf pending nil) how arg))
                   (how (emit (ecase how
                                (:false `(op2 f ,arg))
                                (:switch `(op2 z ,arg))
                                (:return '(op n7))
                                (:goto '(op n6))))))))
      (loop for o = (read-char in nil nil) while o
            do (case o
                 (#\Newline)
                 (#\f (finish :false (sym "L~O" (getw))))
                 (#\z (finish :switch (sym "L~O" (getw))))
                 (#\n (let ((a (getw)))
                        (case a
                          (6 (finish :goto))
                          (7 (finish :return))
                          (9 (finish) (emit '(op n11)))
                          (1 (push (list 'call (pop stack)) stack))
                          (2 (push (length stack) marks))
                          (3 (let* ((nargs (- (length stack) (pop marks)))
                                    (args (reverse (subseq stack 0 nargs))))
                               (setf stack (nthcdr nargs stack))
                               (push (list* 'call (pop stack) args) stack)))
                          (4 (let* ((r (pop stack)) (l (pop stack)))
                               (push (build-unary 3 (list 'b #o14 l r)) stack)))
                          (t (error "ba: n ~O" a)))))
                 (#\E (loop while stack do (finish) (setf pending (pop stack))))
                 (#\x (push (list 'x (readsym)) stack))
                 (#\a (push (list 'a (getw)) stack))
                 (#\c (push (list 'c (getw)) stack))
                 (#\i (push (list 'i (getw)) stack))
                 (#\< (push (cons 's (readstring)) stack))
                 (#\u (push (build-unary (getw) (pop stack)) stack))
                 (#\b (let* ((n (getw)) (r (pop stack)) (l (pop stack)))
                        (push (list 'b n l r) stack)))
                 (#\? (let* ((n (getw)) (b (pop stack)) (a (pop stack)) (c (pop stack)))
                        (push (list '? n c a b) stack)))
                 ;; a && b is a ? (b ? 1 : 0) : 0, a || b is a ? 1 : (b ? 1 : 0)
                 ((#\A #\O)
                  (let* ((n (getw)) (b (pop stack)) (a (pop stack))
                         (bb (list '? (+ n 2) b '(c 1) '(c 0))))
                    (push (if (char= o #\A) (list '? n a bb '(c 0)) (list '? n a '(c 1) bb)) stack)))
                 (t (finish)
                    (case o
                      (#\L (emit (sym "L~O" (getw))))
                      (#\q (let* ((l (getw)) (v (getw))) (emit `(= ,(sym "L~O" l) ,v))))
                      (#\g (emit (readsym)))
                      (#\e (emit '(word (+ here 1))) (setf *ilbl* *loc*) (incf *loc*))
                      (#\v (emit '(word (+ here 1))))
                      (#\l (emit `(word ,(sym "L~O" (getw)))))
                      (#\o (emit (getw)))
                      (#\r (emit `(block ,(getw))))
                      (#\p (flush-pool) (emit (sym "LL~O" *ilbl*)))
                      (#\k (let ((n (1+ (getw))))
                             (emit (if *native* `(jrst (+ here ,n)) `(op2 t (+ here ,n))))))
                      (#\t (let ((l (sym "L~O" (getw))))
                             (emit (if *native* `(jrst ,l) `(op2 t ,l)))))
                      (#\y (emit `(op2 y ,(getw))))
                      (#\s (setf *stklvl* (getw) *drop* t stack '() marks '()))
                      (#\S (setf *setstk* t))
                      (t (error "ba: unknown code ~S" o))))))
      (finish)
      (flush-pool))
    (nreverse *out*)))

(defun ba-file (file)
  (with-open-file (in file) (ba-stream in)))
