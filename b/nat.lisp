;;;; The native code generator, as a filter: B intermediate code in,
;;;; assembly for as10 out.
;;;;
;;;;   sbcl --script nat.lisp prog.i prog.s
;;;;
;;;; It stands where ba.b stands (bc -> ba -> as10) and can be left out:
;;;; ba.b writes threaded code for the same intermediate code, and the
;;;; two kinds of code call each other.  The generator itself is ba.lisp.

(defpackage :lap (:use :cl) (:export #:word36))
(defun lap:word36 (n) (ldb (byte 36 0) n))

(load (merge-pathnames "ba.lisp" *load-truename*))
(setf *native* t)

(defun local-label-p (x)
  "L12, LL3 and LLL4 are labels local to one compiled file."
  (let* ((n (symbol-name x)) (i (position #\L n :test #'char/=)))
    (and i (> i 0) (every #'digit-char-p (subseq n i)))))

(defun s-name (x)
  (let ((n (symbol-name x)))
    (cond ((eq x 'here) ".")
          ((local-label-p x) (format nil "%~A" n))
          ((char= (char n 0) #\_) n)          ; B's own names keep their case
          (t (string-downcase n)))))

(defun s-expr (e)
  (cond ((integerp e) (format nil "~:[~;-~]~O" (minusp e) (abs e)))
        ((symbolp e) (s-name e))
        ((member (first e) '(+ -))
         (format nil (if (eq (first e) '+) "~{~A~^+~}" "~{~A~^-~}") (mapcar #'s-expr (rest e))))
        (t (error "nat: ~S" e))))

(defun s-statement (f s)
  (cond ((symbolp f) (format s "~A:~%" (s-name f)))
        ((integerp f) (format s "	~A~%" (s-expr f)))
        (t (let ((args (mapcar #'s-expr (rest f))))
             (case (first f)
               (word (format s "	~A~%" (first args)))
               (op (format s "	JSP 16,b.~A~%" (first args)))
               (op2 (format s "	JSP 16,b.~A~%	~A~%" (first args) (second args)))
               (block (format s "	BLOCK ~A~%" (first args)))
               (= (format s "~A==~A~%" (first args) (second args)))
               (t (format s "	~A~[~; ~A~; ~A,~A~; ~A,~A(~A)~]~%"
                          (symbol-name (first f)) (length args)
                          (first args) (second args) (third args))))))))

(let ((args (rest sb-ext:*posix-argv*)))
  (handler-case
      (with-open-file (s (second args) :direction :output :if-exists :supersede)
        (dolist (f (ba-file (first args))) (s-statement f s)))
    (error (c)
      (format *error-output* "nat: ~A~%" c)
      (sb-ext:exit :code 1))))
