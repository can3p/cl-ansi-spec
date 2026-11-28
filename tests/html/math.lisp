;;;; tests/html/math.lisp
;;;;
;;;; Tests of the MathML renderers (src/html/math.lisp), one per construct:
;;;; real formulas of the spec built with BUILD-FIXTURE, and formulas made
;;;; here for what the spec has no instance of (limits, an equation number,
;;;; a style change, \mathchoice, a thickness).

(in-package #:cl-ansi-spec/tests)

(define-test math-render
  :parent html
  :description "Math as MathML Core.")

(defun math-render-string (item &key phrasing)
  "What rendering ITEM writes, inside a p when PHRASING."
  (with-output-to-string (stream)
    (let ((emitter (html:make-emitter stream "chapters/_43.html")))
      (if phrasing
          (html:with-element (emitter :p) (html:render item emitter))
          (html:render item emitter)))))

(defun math-real-formulas (job file first last)
  "The :math nodes, at any depth, built from lines FIRST to LAST of FILE
(a chapter job's), in order."
  (let ((formulas '()))
    (model:walk-nodes (lambda (node) (when (eq (model:node-kind node) :math) (push node formulas)))
                      (model:build-fixture job :file file :lines (list first last)))
    (nreverse formulas)))

(defun math-test-formula (&rest content)
  "A formula of CONTENT, made here."
  (pages-test-node :math :content content))

(defun math-test-char (text &optional (class :ord) &rest initargs)
  "An ordinary noad of CLASS holding the character TEXT."
  (apply #'pages-test-node :math-noad :class class
         :nucleus (list (pages-test-node :math-char :text text)) initargs))

(define-test math-real-display
  :parent math-render
  ;; dict-numbers.tex:1435: $$ \ff{arccos} z = {\pi\over2} - \ff{arcsin} z $$
  (let ((formula (first (math-real-formulas "chap-12" "dict-numbers.tex" 1435 1435))))
    (true formula)
    (is string= (format nil "<div class=\"display-math\"><math display=\"block\">~
<mtext class=\"code\" mathvariant=\"monospace\">arccos</mtext><mi>z</mi>~
<mo form=\"infix\">=</mo><mfrac><mi>π</mi><mn>2</mn></mfrac>~
<mo form=\"infix\">−</mo><mtext class=\"code\" mathvariant=\"monospace\">arcsin</mtext>~
<mi>z</mi></math></div>~%")
        (math-render-string formula))))

(define-test math-real-fraction-inline
  :parent math-render
  ;; dict-structures/dict-numbers: an inline fraction, 1+$1\over2$
  (let ((out (math-render-string (first (math-real-formulas "chap-12" "dict-numbers.tex" 1173 1173)))))
    (true (search "<math><mfrac><mn>1</mn><mn>2</mn></mfrac></math>" out))))

(define-test math-real-scripts-and-left-right
  :parent math-render
  ;; dict-arrays.tex:27: $\left\{i\sub{0},i\sub{1},\dots,i\sub{r-1}\right\}$
  (let ((out (math-render-string (first (math-real-formulas "chap-15" "dict-arrays.tex" 27 27)))))
    (true (search "<mo form=\"prefix\" stretchy=\"true\" fence=\"true\">{</mo>" out))
    (true (search "<mo form=\"postfix\" stretchy=\"true\" fence=\"true\">}</mo>" out))
    (true (search "<msub><mi>i</mi><mn>0</mn></msub>" out))
    (true (search "<msub><mi>i</mi><mrow><mi>r</mi><mo form=\"infix\">−</mo><mn>1</mn></mrow></msub>" out))))

(define-test math-real-radical
  :parent math-render
  ;; dict-numbers.tex:1411: $$ \ff{arcsin} z = -i\ \ff{log} \Bigl(iz+\sqrt{1-z^2}\Bigr) $$
  (let ((out (math-render-string (first (math-real-formulas "chap-12" "dict-numbers.tex" 1411 1411)))))
    (true (search "<msqrt><mn>1</mn><mo form=\"infix\">−</mo><msup><mi>z</mi><mn>2</mn></msup></msqrt>" out))
    (true (search "<mtext class=\"code\" mathvariant=\"monospace\">log</mtext>" out))))

(define-test math-no-html-inside-math
  :parent math-render
  :description "Nothing but MathML stands between <math> and </math>: an inline
or a block in a formula is the text of an mtext."
  (dolist (spec '(("chap-12" "dict-numbers.tex" 1170 1180) ("chap-12" "dict-numbers.tex" 1405 1445)
                  ("chap-15" "dict-arrays.tex" 20 40)))
    (let ((formulas (apply #'math-real-formulas spec)))
      (true formulas)
      (dolist (formula formulas)
        (let* ((out (math-render-string formula))
               (start (search "<math" out))
               (end (search "</math>" out :from-end t)))
          (true (and start end))
          (let ((inside (subseq out start end)))
            (false (or (search "<span" inside) (search "<div" inside) (search "<a " inside)
                       (search "<code" inside) (search "<em" inside))
                   "HTML inside <math>: ~A" inside)))))))

(define-test math-inline-in-noad
  :parent math-render
  (let* ((code (pages-test-node :code :content '("arccos")))
         (strong (pages-test-node :strong :content '("n")))
         (formula (math-test-formula
                   (pages-test-node :math-noad :class :ord :nucleus (list code)
                                                :superscript (list strong)))))
    (is string= "<math><msup><mtext class=\"code\" mathvariant=\"monospace\">arccos</mtext><mtext class=\"strong\" mathvariant=\"bold\">n</mtext></msup></math>"
        (math-render-string formula))))

(define-test math-classes-and-digit-runs
  :parent math-render
  (let ((formula (math-test-formula
                  (math-test-char "1") (math-test-char "2") (math-test-char "x")
                  (math-test-char "+" :bin) (math-test-char "=" :rel)
                  (math-test-char "(" :open) (math-test-char ")" :close)
                  (math-test-char "," :punct) (math-test-char "∑" :op))))
    (is string= (format nil "<math><mn>12</mn><mi>x</mi><mo form=\"infix\">+</mo>~
<mo form=\"infix\">=</mo><mo form=\"prefix\" stretchy=\"false\">(</mo>~
<mo form=\"postfix\" stretchy=\"false\">)</mo><mo>,</mo><mo>∑</mo></math>")
        (math-render-string formula))))

(define-test math-words-and-blanks
  :parent math-render
  (let ((formula (math-test-formula (math-test-char "to") (math-test-char " ")
                                    (pages-test-node :math-char :text " () "))))
    (is string= (format nil "<math><mtext>to</mtext><mspace width=\"0.333em\"></mspace>~
<mtext>~C()~C</mtext></math>" (code-char #xA0) (code-char #xA0))
        (math-render-string formula))))

(define-test math-scripts-and-limits
  :parent math-render
  (flet ((out (&rest initargs)
           (math-render-string
            (math-test-formula
             (apply #'math-test-char "∑" :op
                    :subscript (list (math-test-char "i")) :superscript (list (math-test-char "n"))
                    initargs)))))
    (is string= "<math><msubsup><mo>∑</mo><mi>i</mi><mi>n</mi></msubsup></math>" (out))
    (is string= "<math><munderover><mo>∑</mo><mi>i</mi><mi>n</mi></munderover></math>"
        (out :limits :limits))
    (is string= "<math><msubsup><mo>∑</mo><mi>i</mi><mi>n</mi></msubsup></math>"
        (out :limits :no-limits)))
  ;; An operator whose limits the source did not say goes above and below in a display.
  (is string= "<div class=\"display-math\"><math display=\"block\"><munder><mo>∑</mo><mi>i</mi></munder></math></div>
"
      (math-render-string
       (pages-test-node :math :display t
                              :content (list (math-test-char "∑" :op :subscript (list (math-test-char "i")))))))
  (is string= "<math><msup><mi>x</mi><mrow></mrow></msup></math>"
      (math-render-string (math-test-formula
                           (pages-test-node :math-noad :class :ord
                                            :nucleus (list (pages-test-node :math-char :text "x"))
                                            :superscript (list (pages-test-node :math-noad :class :ord)))))))

(define-test math-fractions
  :parent math-render
  (flet ((fraction (&rest initargs)
           (math-render-string
            (math-test-formula
             (apply #'pages-test-node :math-fraction
                    :numerator (list (math-test-char "a")) :denominator (list (math-test-char "b"))
                    initargs)))))
    (is string= "<math><mfrac><mi>a</mi><mi>b</mi></mfrac></math>" (fraction))
    (is string= "<math><mfrac linethickness=\"0\"><mi>a</mi><mi>b</mi></mfrac></math>"
        (fraction :no-rule t))
    (is string= "<math><mfrac linethickness=\"1.33px\"><mi>a</mi><mi>b</mi></mfrac></math>"
        (fraction :thickness "1.0pt"))
    (is string= "<math><mfrac linethickness=\"2.00px\"><mi>a</mi><mi>b</mi></mfrac></math>"
        (fraction :thickness "1.5bp"))
    (is string= "<math><mfrac linethickness=\"0.500em\"><mi>a</mi><mi>b</mi></mfrac></math>"
        (fraction :thickness "0.5em"))
    (is string= "<math><mfrac linethickness=\"0.66px\"><mi>a</mi><mi>b</mi></mfrac></math>"
        (fraction :thickness ".5pt"))
    ;; An unreadable thickness is the default's.
    (is string= "<math><mfrac><mi>a</mi><mi>b</mi></mfrac></math>" (fraction :thickness "\\fontdimen8"))
    (is string= "<math><mrow><mo form=\"prefix\" stretchy=\"true\" fence=\"true\">(</mo><mfrac><mi>a</mi><mi>b</mi></mfrac><mo form=\"postfix\" stretchy=\"true\" fence=\"true\">)</mo></mrow></math>"
        (fraction :left-delimiter "(" :right-delimiter ")")))
  ;; An empty numerator is an empty mrow: an mfrac needs two children.
  (is string= "<math><mfrac><mrow></mrow><mrow></mrow></mfrac></math>"
      (math-render-string (math-test-formula (pages-test-node :math-fraction)))))

(define-test math-radical-accent-underline
  :parent math-render
  (flet ((out (class &rest initargs)
           (math-render-string
            (math-test-formula
             (apply #'pages-test-node :math-noad :class class
                    :nucleus (list (math-test-char "x")) initargs)))))
    (is string= "<math><msqrt><mi>x</mi></msqrt></math>" (out :radical :delimiter "√"))
    (is string= "<math><msup><msqrt><mi>x</mi></msqrt><mn>2</mn></msup></math>"
        (out :radical :delimiter "√" :superscript (list (math-test-char "2"))))
    (is string= "<math><mover accent=\"true\"><mi>x</mi><mo stretchy=\"false\">^</mo></mover></math>"
        (out :accent :delimiter "^"))
    (is string= (format nil "<math><mover accent=\"true\"><mi>x</mi><mo stretchy=\"true\">~C</mo></mover></math>"
                        (code-char #x203E))
        (out :overline))
    (is string= "<math><munder accentunder=\"true\"><mi>x</mi><mo stretchy=\"true\">_</mo></munder></math>"
        (out :underline))
    (is string= "<math><mi>x</mi></math>" (out :inner))
    (is string= "<math><mi>x</mi></math>" (out :vcenter))))

(define-test math-nested-formula
  :parent math-render
  :description "A formula inside a formula's list (a box in an underline) is an
mrow of its content, never a <math> in a <math>."
  (is string= "<math><mrow><mi>a</mi><mi>b</mi></mrow></math>"
      (math-render-string
       (math-test-formula
        (pages-test-node :math-noad :class :ord
                                    :nucleus (list (math-test-formula (math-test-char "a")
                                                                      (math-test-char "b"))))))))

(define-test math-style-change-and-choice
  :parent math-render
  (is string= "<math><mi>a</mi><mstyle displaystyle=\"false\" scriptlevel=\"1\"><mi>b</mi><mi>c</mi></mstyle></math>"
      (math-render-string
       (math-test-formula (math-test-char "a")
                          (pages-test-node :math-style-change :style :script)
                          (math-test-char "b") (math-test-char "c"))))
  (flet ((choice (display)
           (math-render-string
            (pages-test-node :math :display display
                                   :content (list (pages-test-node
                                                   :math-choice
                                                   :display (list (math-test-char "D"))
                                                   :text (list (math-test-char "T"))
                                                   :script (list (math-test-char "S"))
                                                   :scriptscript (list (math-test-char "Q"))))))))
    (true (search "<mrow><mi>D</mi></mrow>" (choice t)))
    (true (search "<mrow><mi>T</mi></mrow>" (choice nil))))
  ;; The style in force for a script: the fraction inside a superscript is in scriptscript.
  (true (search "<mrow><mi>Q</mi></mrow>"
                (math-render-string
                 (math-test-formula
                  (pages-test-node
                   :math-noad :class :ord :nucleus (list (math-test-char "x"))
                   :superscript (list (pages-test-node
                                       :math-fraction
                                       :numerator (list (pages-test-node
                                                         :math-choice
                                                         :text (list (math-test-char "T"))
                                                         :script (list (math-test-char "S"))
                                                         :scriptscript (list (math-test-char "Q"))))
                                       :denominator (list (math-test-char "b"))))))))))

(define-test math-equation-number
  :parent math-render
  (flet ((out (&rest initargs)
           (math-render-string
            (apply #'pages-test-node :math :display t :content (list (math-test-char "x"))
                   :equation-number (list (math-test-char "(") (math-test-char "1") (math-test-char ")"))
                   initargs))))
    (is string= "<div class=\"display-math\"><math display=\"block\"><mi>x</mi></math><span class=\"eqno\"><math><mi>(</mi><mn>1</mn><mi>)</mi></math></span></div>
"
        (out))
    (is string= "<div class=\"display-math\"><span class=\"eqno\"><math><mi>(</mi><mn>1</mn><mi>)</mi></math></span><math display=\"block\"><mi>x</mi></math></div>
"
        (out :number-left t)))
  ;; A display inside phrasing content is a span, never a block in a p.
  (is string= "<p><span class=\"display-math\"><math display=\"block\"><mi>x</mi></math></span></p>
"
      (math-render-string (pages-test-node :math :display t :content (list (math-test-char "x")))
                          :phrasing t)))

(define-test math-element-outside-formula
  :parent math-render
  :description "A math element rendered on its own is written in a <math> of its own."
  (is string= "<math><mi>x</mi></math>" (math-render-string (pages-test-node :math-char :text "x")))
  (is equal (quote ()) (html:unrendered-kinds :math)))
