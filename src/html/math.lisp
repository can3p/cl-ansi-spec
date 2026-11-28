;;;; src/html/math.lisp
;;;;
;;;; The renderers of the math area, as MathML Core (docs/site.md, "Math").
;;;; Inside a <math> element everything is MathML: the generic RENDER, which
;;;; writes HTML spans, is never called there; the helpers below walk a
;;;; formula's lists themselves and set an inline or a block, which MathML
;;;; cannot hold, as the text of an mtext.

(in-package #:cl-ansi-spec/html)

(defvar *math-style* :text
  "The style of math in force while a formula is written: :display, :text,
:script or :scriptscript, as the model's MATH-STYLE enum has them.")

(defvar *math-inside-p* nil
  "True while the children of a <math> element are written.")

;;; Styles

(defun math-script-style (style)
  "The style of the scripts of a noad set in STYLE."
  (ecase style
    ((:display :text :script) :script)
    (:scriptscript :scriptscript)))

(defun math-fraction-style (style)
  "The style of a fraction's numerator and denominator in STYLE."
  (ecase style
    (:display :text)
    (:text :script)
    ((:script :scriptscript) :scriptscript)))

(defun math-style-level (style)
  "The scriptlevel of STYLE."
  (ecase style (:display 0) (:text 0) (:script 1) (:scriptscript 2)))

;;; Units: the items of a list, digit runs merged

(defun math-node-p (item kind)
  "True when ITEM is a node of KIND."
  (and (typep item 'node) (eq (node-kind item) kind)))

(defun math-single-char (item)
  "The text of ITEM when it is a :MATH-CHAR, or an :ORD noad that holds
only one and has no scripts; else NIL."
  (cond ((math-node-p item :math-char) (node-field-value item :text))
        ((and (math-node-p item :math-noad)
              (eq (node-field-value item :class) :ord)
              (not (node-field-value item :superscript))
              (not (node-field-value item :subscript))
              (not (node-field-value item :limits)))
         (let ((nucleus (node-field-value item :nucleus)))
           (and (consp nucleus) (null (rest nucleus))
                (math-node-p (first nucleus) :math-char)
                (node-field-value (first nucleus) :text))))))

(defun math-digit-text-p (text)
  "True when TEXT is one ASCII digit."
  (and (stringp text) (= (length text) 1) (char<= #\0 (char text 0) #\9)))

(defun math-empty-noad-p (item)
  "True when ITEM is a noad of nothing: no nucleus, no scripts (TeX's {}),
which shows nothing."
  (and (math-node-p item :math-noad)
       (null (node-field-value item :nucleus))
       (null (node-field-value item :superscript))
       (null (node-field-value item :subscript))))

(defun math-units (items)
  "ITEMS (a list, or one item) as units: each item but the empty noads,
except that a run of digits (ordinary one-digit noads or characters) is
one (:DIGITS \"123\")."
  (let ((items (remove-if #'math-empty-noad-p (if (listp items) items (list items))))
        (units '()))
    (loop while items
          do (let ((text (math-single-char (first items))))
               (if (math-digit-text-p text)
                   (let ((run (loop while (and items (math-digit-text-p (math-single-char (first items))))
                                    collect (math-single-char (pop items)))))
                     (push (list :digits (apply #'concatenate 'string run)) units))
                   (push (pop items) units))))
    (nreverse units)))

;;; Text and tokens

(defun math-pad-text (text)
  "TEXT with a leading and a trailing space made no-break spaces, which
MathML would otherwise trim."
  (let ((text (copy-seq text)))
    (when (and (plusp (length text)) (char= (char text 0) #\Space))
      (setf (char text 0) (code-char #xA0)))
    (when (and (plusp (length text)) (char= (char text (1- (length text))) #\Space))
      (setf (char text (1- (length text))) (code-char #xA0)))
    text))

(defun math-blank-p (text)
  "True when TEXT is only spaces."
  (every (lambda (char) (member char '(#\Space #\Tab #\Newline #.(code-char #xA0)))) text))

(defun math-emit-text-token (emitter text class &key form)
  "Write the token for TEXT, a math character's text, of the noad CLASS
(NIL for a character outside a noad): a blank an mspace, a word of
several characters an mtext, a digit an mn, a letter an mi, and an
operator-like symbol an mo; FORM is the mo's form."
  (cond ((math-blank-p text)
         (emit-element emitter :mspace '(:width "0.333em")))
        ((> (length text) 1)
         (emit-element emitter :mtext nil (math-pad-text text)))
        ((member class '(:bin :rel :op :punct))
         (emit-element emitter :mo (list :form form) text))
        ((member class '(:open :close))
         (emit-element emitter :mo (list :form form :stretchy "false") text))
        ((char<= #\0 (char text 0) #\9)
         (emit-element emitter :mn nil text))
        (t (emit-element emitter :mi nil text))))

(defun math-class-form (class)
  "The form of the mo of a character of CLASS, or NIL for the default."
  (case class (:open "prefix") (:close "postfix") (:bin "infix") (:rel "infix")))

(defun math-inline-attributes (node)
  "The attributes of the mtext that sets the inline or block NODE."
  (case (node-kind node)
    (:code '(:class "code" :mathvariant "monospace"))
    (:emphasis '(:class "emphasis" :mathvariant "italic"))
    (:strong '(:class "strong" :mathvariant "bold"))
    (t (list :class (string-downcase (symbol-name (node-kind node)))))))

(defun math-emit-text-node (node emitter)
  "Write the inline or block NODE, which MathML cannot hold, as the text of
an mtext (its links and markup are lost, its words are not)."
  (let ((text (plain-text node)))
    (if (math-blank-p text)
        (emit-element emitter :mspace '(:width "0.333em"))
        (emit-element emitter :mtext (math-inline-attributes node) (math-pad-text text)))))

;;; Lists

(defun math-write-group (items emitter)
  "Write ITEMS (a list of math elements and inlines) as exactly one
MathML element: the element itself when it is one, else an mrow (an
empty mrow for none)."
  (let ((units (math-units items)))
    (if (and units (null (rest units)) (not (math-node-p (first units) :math-style-change)))
        (math-write-unit (first units) emitter)
        (with-element (emitter :mrow)
          (math-write-units units emitter)))))

(defun math-write-units (units emitter)
  "Write UNITS in order; a style change holds the units after it, up to
the end of the list (its group)."
  (loop for (unit . rest) on units
        do (if (math-node-p unit :math-style-change)
               (let* ((*math-style* (node-field-value unit :style)))
                 (with-element (emitter :mstyle
                                        :displaystyle (if (eq *math-style* :display) "true" "false")
                                        :scriptlevel (math-style-level *math-style*))
                   (math-write-units rest emitter))
                 (return))
               (math-write-unit unit emitter))))

(defun math-write-unit (unit emitter)
  "Write one UNIT: a digit run, a math node, or an inline or block."
  (cond ((stringp unit)
         (emit-element emitter :mtext nil (math-pad-text unit)))
        ((consp unit)
         (emit-element emitter :mn nil (second unit)))
        (t (case (node-kind unit)
             (:math-char (math-emit-text-token emitter (node-field-value unit :text) nil))
             (:math-noad (math-write-noad unit emitter))
             (:math-fraction (math-write-fraction unit emitter))
             (:math-delimiter (math-write-delimiter unit emitter))
             (:math-style-change (math-write-units (list unit) emitter))
             (:math-choice (math-write-choice unit emitter))
             (:math (math-write-group (node-field-value unit :content) emitter))
             (t (math-emit-text-node unit emitter))))))

;;; Noads

(defun math-write-nucleus (noad emitter)
  "Write the nucleus of NOAD, a character by its class, as one element."
  (let* ((class (node-field-value noad :class))
         (nucleus (node-field-value noad :nucleus))
         (units (math-units nucleus)))
    (if (and units (null (rest units))
             (math-node-p (first units) :math-char))
        (math-emit-text-token emitter (node-field-value (first units) :text) class
                              :form (math-class-form class))
        (math-write-group nucleus emitter))))

(defun math-write-base (noad emitter)
  "Write the nucleus of NOAD as the one element scripts attach to: a
radical an msqrt, an accent, underline or overline the bar or accent over
or under it, anything else its nucleus."
  (let ((class (node-field-value noad :class))
        (delimiter (node-field-value noad :delimiter)))
    (case class
      (:radical
       (with-element (emitter :msqrt)
         (math-write-units (math-units (node-field-value noad :nucleus)) emitter)))
      (:accent
       (with-element (emitter :mover :accent "true")
         (math-write-nucleus noad emitter)
         (emit-element emitter :mo '(:stretchy "false") (or delimiter "^"))))
      (:overline
       (with-element (emitter :mover :accent "true")
         (math-write-nucleus noad emitter)
         (emit-element emitter :mo '(:stretchy "true") (string (code-char #x203E)))))
      (:underline
       (with-element (emitter :munder :accentunder "true")
         (math-write-nucleus noad emitter)
         (emit-element emitter :mo '(:stretchy "true") "_")))
      ((:inner :vcenter)
       (math-write-group (node-field-value noad :nucleus) emitter))
      (t (math-write-nucleus noad emitter)))))

(defun math-limits-p (noad)
  "True when the scripts of NOAD go above and below its nucleus: when the
source said so, or, for an operator it did not say anything of, in a
display (TeX's own rule)."
  (case (node-field-value noad :limits)
    (:limits t)
    (:no-limits nil)
    (t (and (eq (node-field-value noad :class) :op) (eq *math-style* :display)))))

(defun math-write-noad (noad emitter)
  "Write NOAD: its base, with the scripts it has."
  (let ((sup (node-field-value noad :superscript))
        (sub (node-field-value noad :subscript)))
    (if (not (or sup sub))
        (math-write-base noad emitter)
        (let ((limits (math-limits-p noad)))
          (let ((tag (cond ((and sup sub) (if limits :munderover :msubsup))
                           (sup (if limits :mover :msup))
                           (t (if limits :munder :msub)))))
            (with-element (emitter tag)
              (math-write-base noad emitter)
              (let ((*math-style* (math-script-style *math-style*)))
                (when sub (math-write-group sub emitter))
                (when sup (math-write-group sup emitter)))))))))

;;; Fractions, delimiters, choices

(defparameter *math-units-px*
  '(("pt" . #.(/ 96 72.27d0)) ("bp" . #.(/ 96 72d0)) ("pc" . #.(* 12 (/ 96 72.27d0)))
    ("in" . 96d0) ("cm" . #.(/ 96 2.54d0)) ("mm" . #.(/ 96 25.4d0))
    ("dd" . #.(* (/ 1238 1157d0) (/ 96 72.27d0)))
    ("cc" . #.(* 12 (/ 1238 1157d0) (/ 96 72.27d0)))
    ("sp" . #.(/ 96 72.27d0 65536)) ("px" . 1d0))
  "TeX's units of length, each in CSS pixels.")

(defun math-thickness-px (thickness)
  "THICKNESS, a dimension as TeX writes it (\"1.0pt\"), as a CSS length in
px (em and ex are kept); NIL for what is not one."
  (let* ((text (string-trim " " thickness))
         (end (position-if-not (lambda (char) (or (digit-char-p char) (find char "+-."))) text))
         (number (and end (plusp end) (subseq text 0 end)))
         (unit (and end (string-downcase (string-trim " " (subseq text end))))))
    (when (and number unit (every (lambda (c) (or (digit-char-p c) (find c "+-."))) number))
      (let ((value (ignore-errors
                    (let ((*read-default-float-format* 'double-float))
                      (let ((read (read-from-string (if (char= (char number 0) #\.)
                                                        (concatenate 'string "0" number)
                                                        number))))
                        (and (realp read) read))))))
        (when value
          (cond ((member unit '("em" "ex") :test #'string=)
                 (format nil "~,3Fem" value))
                ((assoc unit *math-units-px* :test #'string=)
                 (format nil "~,2Fpx" (* value (cdr (assoc unit *math-units-px* :test #'string=)))))))))))

(defun math-write-delimiter-token (text emitter &key form)
  "Write a stretchy mo for the delimiter TEXT (nothing for NIL)."
  (when text
    (emit-element emitter :mo (list :form form :stretchy "true" :fence "true") text)))

(defun math-write-fraction (fraction emitter)
  "Write FRACTION as an mfrac, in an mrow with its delimiters when it has them."
  (let ((left (node-field-value fraction :left-delimiter))
        (right (node-field-value fraction :right-delimiter))
        (thickness (cond ((node-field-value fraction :no-rule) "0")
                         ((node-field-value fraction :thickness)
                          (math-thickness-px (node-field-value fraction :thickness))))))
    (flet ((write-mfrac ()
             (let ((*math-style* (math-fraction-style *math-style*)))
               (with-element (emitter :mfrac :linethickness thickness)
                 (math-write-group (node-field-value fraction :numerator) emitter)
                 (math-write-group (node-field-value fraction :denominator) emitter)))))
      (if (or left right)
          (with-element (emitter :mrow)
            (math-write-delimiter-token left emitter :form "prefix")
            (write-mfrac)
            (math-write-delimiter-token right emitter :form "postfix"))
          (write-mfrac)))))

(defun math-write-delimiter (delimiter emitter)
  "Write \\left or \\right as a stretchy mo (the null delimiter nothing)."
  (math-write-delimiter-token (node-field-value delimiter :text) emitter
                              :form (if (node-field-value delimiter :right) "postfix" "prefix")))

(defun math-write-choice (choice emitter)
  "Write the choice of CHOICE for the style in force."
  (with-element (emitter :mrow)
    (math-write-units (math-units (node-field-value choice *math-style*)) emitter)))

;;; The formula

(defun math-write-formula (items emitter &key display)
  "Write ITEMS as a <math> element, block-level when DISPLAY."
  (let ((*math-style* (if display :display :text))
        (*math-inside-p* t))
    (with-element (emitter :math :display (and display "block"))
      (math-write-units (math-units items) emitter))))

(define-renderer :math (formula emitter)
  (let ((display (node-field-value formula :display))
        (number (node-field-value formula :equation-number)))
    (if (not display)
        (math-write-formula (node-field-value formula :content) emitter)
        (with-element (emitter (if (emitter-phrasing-p emitter) :span :div)
                               :class "display-math")
          (flet ((write-number ()
                   (when number
                     (with-element (emitter :span :class "eqno")
                       (math-write-formula number emitter)))))
            (when (node-field-value formula :number-left) (write-number))
            (math-write-formula (node-field-value formula :content) emitter :display t)
            (unless (node-field-value formula :number-left) (write-number)))))))

(defun math-render-element (node emitter)
  "Render NODE, an element of a formula's list met outside one: in a
<math> of its own."
  (if *math-inside-p*
      (math-write-unit node emitter)
      (math-write-formula (list node) emitter)))

(define-renderer :math-noad (node emitter)
  (math-render-element node emitter))

(define-renderer :math-char (node emitter)
  (math-render-element node emitter))

(define-renderer :math-fraction (node emitter)
  (math-render-element node emitter))

(define-renderer :math-delimiter (node emitter)
  (math-render-element node emitter))

(define-renderer :math-style-change (node emitter)
  (math-render-element node emitter))

(define-renderer :math-choice (node emitter)
  (math-render-element node emitter))
