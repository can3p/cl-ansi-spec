;;;; tests/html/tables.lisp
;;;;
;;;; Tests of the table and figure renderers (src/html/tables.lisp), on
;;;; hand-made nodes; the nodes built from the spec are in blocks.lisp.

(in-package #:cl-ansi-spec/tests)

(define-test blocks-table
  :parent blocks
  :description "The heading row in a thead (th), the rest in a tbody; a
cell spanning columns has colspan; an empty cell is kept."
  (is string= (format nil "<table class=\"table\"><thead><tr><th scope=\"col\">H</th>~
                           <th scope=\"col\"></th></tr>~%</thead>~%~
                           <tbody><tr><td colspan=\"2\">a</td></tr>~%</tbody>~%</table>~%")
      (blocks-test-html
       (blocks-test-node
        :table
        :rows (list (blocks-test-node :row :header t
                                           :cells (list (blocks-test-node :cell :content '("H"))
                                                        (blocks-test-node :cell)))
                    (blocks-test-node :row
                                      :cells (list (blocks-test-node :cell :columns 2
                                                                           :content '("a")))))))))

(define-test blocks-figure
  :parent blocks
  :description "A figure: its fragment, its source, its content, its
caption with the number."
  (is string= (format nil "<figure class=\"figure\" id=\"fig-_43hap_54wo_2Ffig-1\" data-src=\"test.tex:1\">~
                           <p>in</p>~%<figcaption><span class=\"figure-number\">Figure 2-1.</span> Cap~
                           </figcaption>~%</figure>~%")
      (blocks-test-html (blocks-test-node :figure :id "ChapTwo/fig-1" :number "2-1"
                                                  :caption '("Cap")
                                                  :content (list (blocks-test-node
                                                                  :paragraph :content '("in")))))))

