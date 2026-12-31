/* s.c -- generated via skint scm2c.ssc s.scm */

char *s_code[] = {

  "S", "let-syntax",
  "l4:y12:syntax-rules;n;l2:l2:y1:_;l2:l2:y2:kw;y4:init;;y3:...;;;l1:y5:b"
  "egin;;;l2:py1:_;pl2:l2:y2:kw;y4:init;;y3:...;;y5:forms;;;l3:py13:synta"
  "x-lambda;pl2:y2:kw;y3:...;;y5:forms;;;y4:init;y3:...;;;",

  "S", "letrec-syntax",
  "l3:y12:syntax-rules;n;l2:py1:_;pl2:l2:y3:key;y5:trans;;y3:...;;y5:form"
  "s;;;py4:body;pl3:y13:define-syntax;y3:key;y5:trans;;py3:...;y5:forms;;"
  ";;;",

  "S", "letrec",
  "l3:y12:syntax-rules;n;l2:py1:_;pl2:l2:y3:var;y4:init;;y3:...;;y5:forms"
  ";;;py4:body;pl3:y6:define;y3:var;y4:init;;py3:...;y5:forms;;;;;",

  "S", "letrec*",
  "l3:y12:syntax-rules;n;l2:py1:_;pl2:l2:y3:var;y4:expr;;y3:...;;y5:forms"
  ";;;l5:y3:let;l2:l2:y3:var;f;;y3:...;;l3:y4:set!;y3:var;y4:expr;;y3:..."
  ";py4:body;y5:forms;;;;",

  "S", "let",
  "l5:y12:syntax-rules;n;l2:py1:_;pn;y5:forms;;;py4:body;y5:forms;;;l2:py"
  "1:_;pl2:l2:y3:var;y4:init;;y3:...;;y5:forms;;;l3:py6:lambda;pl2:y3:var"
  ";y3:...;;y5:forms;;;y4:init;y3:...;;;l2:py1:_;py4:name;pl2:l2:y3:var;y"
  "4:init;;y3:...;;y5:forms;;;;l3:l3:y6:letrec;l1:l2:y4:name;py6:lambda;p"
  "l2:y3:var;y3:...;;y5:forms;;;;;y4:name;;y4:init;y3:...;;;",

  "S", "let*",
  "l4:y12:syntax-rules;n;l2:py1:_;pn;y5:forms;;;py4:body;y5:forms;;;l2:py"
  "1:_;ppy5:first;y4:more;;y5:forms;;;l3:y3:let;l1:y5:first;;py4:let*;py4"
  ":more;y5:forms;;;;;",

  "S", "let*-values",
  "l5:y12:syntax-rules;n;l2:py1:_;pn;y5:forms;;;py4:body;y5:forms;;;l2:py"
  "1:_;ppl2:l1:y1:a;;y1:x;;y2:b*;;y5:forms;;;l3:y3:let;l1:l2:y1:a;y1:x;;;"
  "py11:let*-values;py2:b*;y5:forms;;;;;l2:py1:_;ppl2:y2:aa;y1:x;;y2:b*;;"
  "y5:forms;;;l3:y16:call-with-values;l3:y6:lambda;n;y1:x;;l3:y6:lambda;y"
  "2:aa;py11:let*-values;py2:b*;y5:forms;;;;;;",

  "S", "%let-values-loop",
  "l6:y12:syntax-rules;n;l2:py1:_;pl2:y5:new-b;y3:...;;py6:new-aa;py1:x;p"
  "y6:map-b*;pn;pn;y5:forms;;;;;;;;l3:y11:let*-values;l3:y5:new-b;y3:...;"
  "l2:y6:new-aa;y1:x;;;py3:let;py6:map-b*;y5:forms;;;;;l2:py1:_;pl2:y5:ne"
  "w-b;y3:...;;py6:new-aa;py5:old-x;py6:map-b*;pn;ppl2:y2:aa;y1:x;;y2:b*;"
  ";y5:forms;;;;;;;;py16:%25let-values-loop;pl3:y5:new-b;y3:...;l2:y6:new"
  "-aa;y5:old-x;;;pn;py1:x;py6:map-b*;py2:aa;py2:b*;y5:forms;;;;;;;;;l2:p"
  "y1:_;py6:new-b*;pl2:y5:new-a;y3:...;;py1:x;pl2:y5:map-b;y3:...;;ppy1:a"
  ";y2:aa;;py2:b*;y5:forms;;;;;;;;py16:%25let-values-loop;py6:new-b*;pl3:"
  "y5:new-a;y3:...;y5:tmp-a;;py1:x;pl3:y5:map-b;y3:...;l2:y1:a;y5:tmp-a;;"
  ";py2:aa;py2:b*;y5:forms;;;;;;;;;l2:py1:_;py6:new-b*;pl2:y5:new-a;y3:.."
  ".;;py1:x;pl2:y5:map-b;y3:...;;py1:a;py2:b*;y5:forms;;;;;;;;py16:%25let"
  "-values-loop;py6:new-b*;ppy5:new-a;py3:...;y5:tmp-a;;;py1:x;pl3:y5:map"
  "-b;y3:...;l2:y1:a;y5:tmp-a;;;pn;py2:b*;y5:forms;;;;;;;;;",

  "S", "let-values",
  "l4:y12:syntax-rules;n;l2:py1:_;pn;y5:forms;;;py3:let;pn;y5:forms;;;;l2"
  ":py1:_;ppl2:y2:aa;y1:x;;y2:b*;;y5:forms;;;py16:%25let-values-loop;pn;p"
  "n;py1:x;pn;py2:aa;py2:b*;y5:forms;;;;;;;;;",

  "S", "%define-values-loop",
  "l5:y12:syntax-rules;n;l2:l5:y1:_;y6:new-aa;l2:l2:y1:a;y5:tmp-a;;y3:..."
  ";;n;y1:x;;l4:y5:begin;l3:y6:define;y1:a;l1:y5:begin;;;y3:...;l3:y6:def"
  "ine;n;l3:y16:call-with-values;l3:y6:lambda;n;y1:x;;l4:y6:lambda;y6:new"
  "-aa;l3:y4:set!;y1:a;y5:tmp-a;;y3:...;;;;;;l2:l5:y1:_;l2:y5:new-a;y3:.."
  ".;;l2:y5:map-a;y3:...;;py1:a;y2:aa;;y1:x;;l5:y19:%25define-values-loop"
  ";l3:y5:new-a;y3:...;y5:tmp-a;;l3:y5:map-a;y3:...;l2:y1:a;y5:tmp-a;;;y2"
  ":aa;y1:x;;;l2:l5:y1:_;l2:y5:new-a;y3:...;;l2:y5:map-a;y3:...;;y1:a;y1:"
  "x;;l5:y19:%25define-values-loop;py5:new-a;py3:...;y5:tmp-a;;;l3:y5:map"
  "-a;y3:...;l2:y1:a;y5:tmp-a;;;n;y1:x;;;",

  "S", "define-values",
  "l4:y12:syntax-rules;n;l2:l3:y1:_;n;y1:x;;l3:y6:define;n;l3:y16:call-wi"
  "th-values;l3:y6:lambda;n;y1:x;;l2:y6:lambda;n;;;;;l2:l3:y1:_;y2:aa;y1:"
  "x;;l5:y19:%25define-values-loop;n;n;y2:aa;y1:x;;;",

  "S", "and",
  "l5:y12:syntax-rules;n;l2:l1:y1:_;;t;;l2:l2:y1:_;y4:test;;y4:test;;l2:p"
  "y1:_;py4:test;y5:tests;;;l4:y2:if;y4:test;py3:and;y5:tests;;f;;;",

  "S", "or",
  "l5:y12:syntax-rules;n;l2:l1:y1:_;;f;;l2:l2:y1:_;y4:test;;y4:test;;l2:p"
  "y1:_;py4:test;y5:tests;;;l3:y3:let;l1:l2:y1:x;y4:test;;;l4:y2:if;y1:x;"
  "y1:x;py2:or;y5:tests;;;;;",

  "S", "cond",
  "l7:y12:syntax-rules;l2:y4:else;y2:=>;;l2:l1:y1:_;;f;;l2:l2:y1:_;py4:el"
  "se;y4:exps;;;py4:body;y4:exps;;;l2:py1:_;pl1:y1:x;;y4:rest;;;l3:y2:or;"
  "y1:x;py4:cond;y4:rest;;;;l2:py1:_;pl3:y1:x;y2:=>;y4:proc;;y4:rest;;;l3"
  ":y3:let;l1:l2:y3:tmp;y1:x;;;py4:cond;pl2:y3:tmp;l2:y4:proc;y3:tmp;;;y4"
  ":rest;;;;;l2:py1:_;ppy1:x;y4:exps;;y4:rest;;;l4:y2:if;y1:x;py4:body;y4"
  ":exps;;py4:cond;y4:rest;;;;",

  "S", "%case-test",
  "l5:y12:syntax-rules;n;l2:l3:y1:_;y1:k;n;;f;;l2:l3:y1:_;y1:k;l1:y5:datu"
  "m;;;l3:y4:eqv?;y1:k;l2:y5:quote;y5:datum;;;;l2:l3:y1:_;y1:k;y4:data;;l"
  "3:y4:memv;y1:k;l2:y5:quote;y4:data;;;;",

  "S", "%case",
  "l7:y12:syntax-rules;l2:y4:else;y2:=>;;l2:l2:y1:_;y3:key;;l1:y5:begin;;"
  ";l2:l3:y1:_;y3:key;l3:y4:else;y2:=>;y7:resproc;;;l2:y7:resproc;y3:key;"
  ";;l2:l3:y1:_;y3:key;l3:y4:else;y4:expr;y3:...;;;l3:y4:body;y4:expr;y3:"
  "...;;;l2:py1:_;py3:key;pl3:l2:y5:datum;y3:...;;y2:=>;y7:resproc;;y7:cl"
  "auses;;;;l4:y2:if;l3:y10:%25case-test;y3:key;l2:y5:datum;y3:...;;;l2:y"
  "7:resproc;y3:key;;py5:%25case;py3:key;y7:clauses;;;;;l2:py1:_;py3:key;"
  "pl3:l2:y5:datum;y3:...;;y4:expr;y3:...;;y7:clauses;;;;l4:y2:if;l3:y10:"
  "%25case-test;y3:key;l2:y5:datum;y3:...;;;l3:y4:body;y4:expr;y3:...;;py"
  "5:%25case;py3:key;y7:clauses;;;;;",

  "S", "case",
  "l3:y12:syntax-rules;n;l2:py1:_;py1:x;y7:clauses;;;l3:y3:let;l1:l2:y3:k"
  "ey;y1:x;;;py5:%25case;py3:key;y7:clauses;;;;;",

  "S", "%do-step",
  "l4:y12:syntax-rules;n;l2:l2:y1:_;y1:x;;y1:x;;l2:l3:y1:_;y1:x;y1:y;;y1:"
  "y;;",

  "S", "do",
  "l3:y12:syntax-rules;n;l2:l5:y1:_;l2:l4:y3:var;y4:init;y4:step;y3:...;;"
  "y3:...;;l3:y4:test;y4:expr;y3:...;;y7:command;y3:...;;l4:y3:let;y4:loo"
  "p;l2:l2:y3:var;y4:init;;y3:...;;l4:y2:if;y4:test;l3:y4:body;y4:expr;y3"
  ":...;;l5:y3:let;n;y7:command;y3:...;l3:y4:loop;l4:y8:%25do-step;y3:var"
  ";y4:step;y3:...;;y3:...;;;;;;",

  "S", "quasiquote",
  "l25:y12:syntax-rules;l4:y7:unquote;y16:unquote-splicing;y10:quasiquote"
  ";y5:quote;;l2:l2:y1:_;y1:x;;l5:y10:quasiquote;i0;n;y1:x;i7;;;l2:py1:_;"
  "pi0;pn;pl2:y7:unquote;y1:x;;py1:s;y2:a*;;;;;;py10:quasiquote;py1:s;py1"
  ":x;y2:a*;;;;;l2:py1:_;pi0;pn;pl1:l2:y16:unquote-splicing;y1:x;;;py1:s;"
  "y2:a*;;;;;;py10:quasiquote;py1:s;py1:x;y2:a*;;;;;l2:py1:_;pi0;pn;ppl2:"
  "y16:unquote-splicing;y1:x;;y1:y;;py1:s;y2:a*;;;;;;py10:quasiquote;pi0;"
  "pn;py1:y;pi1;py1:x;py1:s;y2:a*;;;;;;;;;l2:py1:_;pi0;py1:d;pl2:y10:quas"
  "iquote;y1:x;;py1:s;y2:a*;;;;;;py10:quasiquote;pi0;pl1:y1:d;;pl1:y1:x;;"
  "pi2;py10:quasiquote;py1:s;y2:a*;;;;;;;;;l2:py1:_;pi0;pl1:y1:d;;pl2:y7:"
  "unquote;y1:x;;py1:s;y2:a*;;;;;;py10:quasiquote;pi0;py1:d;pl1:y1:x;;pi2"
  ";py7:unquote;py1:s;y2:a*;;;;;;;;;l2:py1:_;pi0;pl1:y1:d;;pl2:y16:unquot"
  "e-splicing;y1:x;;py1:s;y2:a*;;;;;;py10:quasiquote;pi0;py1:d;pl1:y1:x;;"
  "pi2;py16:unquote-splicing;py1:s;y2:a*;;;;;;;;;l2:py1:_;pi0;py1:d;ppy1:"
  "x;y1:y;;py1:s;y2:a*;;;;;;py10:quasiquote;pi0;py1:d;py1:x;pi3;py1:d;py1"
  ":y;py1:s;y2:a*;;;;;;;;;;l2:py1:_;pi0;py1:d;pv2:y1:x;y3:...;;py1:s;y2:a"
  "*;;;;;;py10:quasiquote;pi0;py1:d;pl2:y1:x;y3:...;;pi5;py1:s;y2:a*;;;;;"
  ";;;l2:py1:_;pi0;py1:d;pzy1:x;;py1:s;y2:a*;;;;;;py10:quasiquote;pi0;py1"
  ":d;py1:x;pi6;py1:s;y2:a*;;;;;;;;l2:py1:_;pi0;py1:d;py1:x;py1:s;y2:a*;;"
  ";;;;py10:quasiquote;py1:s;pl2:y5:quote;y1:x;;y2:a*;;;;;l2:py1:_;pi1;pl"
  "2:y5:quote;y1:y;;pl2:y5:quote;l2:y1:x;y3:...;;;py1:s;y2:a*;;;;;;py10:q"
  "uasiquote;py1:s;pl2:y5:quote;py1:x;py3:...;y1:y;;;;y2:a*;;;;;l2:py1:_;"
  "pi1;py1:y;py1:x;py1:s;y2:a*;;;;;;py10:quasiquote;py1:s;pl3:y6:append;y"
  "1:x;y1:y;;y2:a*;;;;;l2:py1:_;pi2;pl2:y5:quote;y1:y;;py1:c;py1:s;y2:a*;"
  ";;;;;py10:quasiquote;py1:s;pl2:y5:quote;py1:c;y1:y;;;y2:a*;;;;;l2:py1:"
  "_;pi2;py1:y;py1:c;py1:s;y2:a*;;;;;;py10:quasiquote;py1:s;pl3:y4:cons;l"
  "2:y5:quote;y1:c;;y1:y;;y2:a*;;;;;l2:py1:_;pi3;py1:x;py1:d;py1:y;py1:s;"
  "y2:a*;;;;;;;py10:quasiquote;pi0;py1:d;py1:y;pi4;py1:x;py1:s;y2:a*;;;;;"
  ";;;;l2:py1:_;pi4;pl2:y5:quote;y1:y;;pl2:y5:quote;y1:x;;py1:s;y2:a*;;;;"
  ";;py10:quasiquote;py1:s;pl2:y5:quote;py1:x;y1:y;;;y2:a*;;;;;l2:py1:_;p"
  "i4;py1:y;py1:x;py1:s;y2:a*;;;;;;py10:quasiquote;py1:s;pl3:y4:cons;y1:x"
  ";y1:y;;y2:a*;;;;;l2:py1:_;pi5;pl2:y5:quote;l2:y1:x;y3:...;;;py1:s;y2:a"
  "*;;;;;py10:quasiquote;py1:s;pl2:y5:quote;v2:y1:x;y3:...;;;y2:a*;;;;;l2"
  ":py1:_;pi5;py1:x;py1:s;y2:a*;;;;;py10:quasiquote;py1:s;pl2:y12:list->v"
  "ector;y1:x;;y2:a*;;;;;l2:py1:_;pi6;pl2:y5:quote;y1:x;;py1:s;y2:a*;;;;;"
  "py10:quasiquote;py1:s;pl2:y5:quote;zy1:x;;;y2:a*;;;;;l2:py1:_;pi6;py1:"
  "x;py1:s;y2:a*;;;;;py10:quasiquote;py1:s;pl2:y3:box;y1:x;;y2:a*;;;;;l2:"
  "l3:y1:_;i7;y1:x;;y1:x;;",

  "S", "when",
  "l3:y12:syntax-rules;n;l2:py1:_;py4:test;y4:rest;;;l3:y2:if;y4:test;py4"
  ":body;y4:rest;;;;",

  "S", "unless",
  "l3:y12:syntax-rules;n;l2:py1:_;py4:test;y4:rest;;;l3:y2:if;l2:y3:not;y"
  "4:test;;py4:body;y4:rest;;;;",

  "S", "case-lambda",
  "l3:y12:syntax-rules;n;l2:l3:y1:_;py4:args;y5:forms;;y3:...;;l3:y7:lamb"
  "da*;l2:y4:args;py6:lambda;py4:args;y5:forms;;;;y3:...;;;",

  "C", 0,
  "@(y4:box?)@!(y8:promise?)",

  "P", "make-eager-promise",
  "%1.0,tcb]1",

  "P", "make-lazy-promise",
  "%1.0,fcb]1",

  "P", "make-promise",
  "%1.0Y2?{.0]1}.0,@(y18:make-eager-promise)[11",

  "P", "force",
  "%1.0z,.0a?{.0d]2}${.2d[00},.2z,.0a~?{.1za,.1sa.1zd,.1sd.0,.2sz}.3,@(y5"
  ":force)[41",

  "S", "delay-force",
  "l3:y12:syntax-rules;n;l2:l2:y1:_;y1:x;;l2:y17:make-lazy-promise;l3:y6:"
  "lambda;n;y1:x;;;;",

  "S", "delay",
  "l3:y12:syntax-rules;n;l2:l2:y1:_;y1:x;;l2:y11:delay-force;l2:y18:make-"
  "eager-promise;y1:x;;;;",

  "C", 0,
  "&0{%2${.2,.4[01},#0.2,.1,&2{%2.1?{.0:!0]2}.0,:1[21}%x,.3,.2,&2{%1${.2,"
  ":1[01}:!0]1}%x,.2,&1{%0:0^]0}%x,&3{|00|11|22%%}]3}%x,&0{%1#0.0,&1{%2.1"
  "?{.0:!0]2}.0]2}%x,.1,&1{%1.0:!0]1}%x,.2,&1{%0:0^]0}%x,&3{|00|11|22%%}]"
  "1}%x,&2{|10|21%%}@!(y14:make-parameter)",

  "C", 0,
  "n@!(y16:*param-bindings*)",

  "P", "%param-bindings",
  "%0@(y16:*param-bindings*)]0",

  "P", "%set-param-bindings!",
  "%1.0@!(y16:*param-bindings*)]1",

  "P", "%bind-param!",
  "%2.0a,${.2[00},.2sd${t,.5,.4[02}@(y16:*param-bindings*),.2c@!(y16:*par"
  "am-bindings*)]3",

  "P", "%unbind-param!",
  "%1.0a,.1dq~?{${t,.3d,.4a[02}@(y16:*param-bindings*),.1A0,.0?{.0d@!(y16"
  ":*param-bindings*)]2}]2}]1",

  "S", "%parameterize-loop",
  "l4:y12:syntax-rules;n;l2:l5:y1:_;l2:l4:y1:b;y3:new;y5:param;y5:value;;"
  "y3:...;;l2:y6:last-b;y3:...;;n;y4:body;;l3:y3:let;l2:l2:y1:b;l3:y3:let"
  ";l1:l2:y1:p;y5:param;;;l3:y4:cons;y1:p;y1:p;;;;y3:...;;l3:y3:let;l2:l2"
  ":y3:new;l3:l2:y3:car;y1:b;;y5:value;f;;;y3:...;;l4:y12:dynamic-wind;l4"
  ":y6:lambda;n;l3:y12:%25bind-param!;y1:b;y3:new;;y3:...;;py6:lambda;pn;"
  "y4:body;;;l4:y6:lambda;n;l2:y14:%25unbind-param!;y6:last-b;;y3:...;;;;"
  ";;l2:l5:y1:_;l2:y3:arg;y3:...;;y2:bs;pl2:y5:param;y5:value;;y4:rest;;y"
  "4:body;;l5:y18:%25parameterize-loop;l3:y3:arg;y3:...;l4:y1:b;y3:new;y5"
  ":param;y5:value;;;py1:b;y2:bs;;y4:rest;y4:body;;;",

  "S", "parameterize",
  "l3:y12:syntax-rules;n;l2:py1:_;pl2:l2:y5:param;y5:value;;y3:...;;y4:bo"
  "dy;;;l5:y18:%25parameterize-loop;n;n;l2:l2:y5:param;y5:value;;y3:...;;"
  "y4:body;;;",

  "C", 0,
  "'0@!(y11:*rtd-count*)",

  "P", "new-record-type",
  "%2'1,@(y11:*rtd-count*)+@!(y11:*rtd-count*)'(i10),@(y11:*rtd-count*)E8"
  ",'(s1::),.2X4,'(s6:rtd://),Sa4X5]2",

  "S", "%id-eq??",
  "l3:y12:syntax-rules;n;l2:l5:y1:_;y2:id;y1:b;y2:kt;y2:kf;;l3:l3:y13:syn"
  "tax-lambda;l2:y2:id;y2:ok;;l2:l3:y12:syntax-rules;n;l2:l2:y1:_;y1:b;;l"
  "1:y2:id;;;;y2:ok;;;l3:y12:syntax-rules;n;l2:l1:y1:_;;y2:kf;;;l3:y12:sy"
  "ntax-rules;n;l2:l1:y1:_;;y2:kt;;;;;",

  "S", "%id-assq??",
  "l4:y12:syntax-rules;n;l2:l5:y1:_;y2:id;n;y2:kt;y2:kf;;y2:kf;;l2:l5:y1:"
  "_;y2:id;ppy3:id0;y2:r0;;y4:idr*;;y2:kt;y2:kf;;l5:y8:%25id-eq??;y2:id;y"
  "3:id0;py2:kt;y2:r0;;l5:y10:%25id-assq??;y2:id;y4:idr*;y2:kt;y2:kf;;;;",

  "S", "%drt-init",
  "l4:y12:syntax-rules;n;l2:l5:y1:_;y1:r;n;y3:fi*;l2:y1:x;y3:...;;;l4:y5:"
  "begin;y1:x;y3:...;y1:r;;;l2:l5:y1:_;y1:r;py3:id0;y3:id*;;y3:fi*;l2:y1:"
  "x;y3:...;;;l5:y10:%25id-assq??;y3:id0;y3:fi*;l3:y12:syntax-rules;n;l2:"
  "l2:y1:_;y2:i0;;l5:y9:%25drt-init;y1:r;y3:id*;y3:fi*;l3:y1:x;y3:...;l4:"
  "y11:record-set!;y1:r;y2:i0;y3:id0;;;;;;l3:y12:syntax-error;s52:id in d"
  "efine-record-type constructor is not a field:;y3:id0;;;;",

  "S", "%drt-unroll",
  "l5:y12:syntax-rules;n;l2:l8:y1:_;y3:rtn;l3:y5:consn;y2:id;y3:...;;y5:p"
  "redn;n;l2:l2:y1:f;y1:i;;y3:...;;l2:l2:y1:a;y2:ia;;y3:...;;l2:l2:y1:m;y"
  "2:im;;y3:...;;;l8:y5:begin;l3:y6:define;y3:rtn;l3:y15:new-record-type;"
  "l2:y5:quote;y3:rtn;;l2:y5:quote;l2:y1:f;y3:...;;;;;l3:y6:define;y5:con"
  "sn;l3:y6:lambda;l2:y2:id;y3:...;;l3:y3:let;l1:l2:y1:r;l3:y11:make-reco"
  "rd;y3:rtn;l2:y13:syntax-length;l2:y1:f;y3:...;;;;;;l5:y9:%25drt-init;y"
  "1:r;l2:y2:id;y3:...;;l2:l2:y1:f;y1:i;;y3:...;;n;;;;;l3:y6:define;y5:pr"
  "edn;l3:y6:lambda;l1:y3:obj;;l3:y7:record?;y3:obj;y3:rtn;;;;l3:y6:defin"
  "e;y1:a;l3:y6:lambda;l1:y3:obj;;l3:y10:record-ref;y3:obj;y2:ia;;;;y3:.."
  ".;l3:y6:define;y1:m;l3:y6:lambda;l2:y3:obj;y3:val;;l4:y11:record-set!;"
  "y3:obj;y2:im;y3:val;;;;y3:...;;;l2:l8:y1:_;y3:rtn;y3:cf*;y5:predn;l3:l"
  "2:y2:fn;y4:accn;;y3:fam;y3:...;;l2:l2:y1:f;y1:i;;y3:...;;l2:y2:ai;y3:."
  "..;;l2:y2:mi;y3:...;;;l8:y11:%25drt-unroll;y3:rtn;y3:cf*;y5:predn;l2:y"
  "3:fam;y3:...;;l3:l2:y1:f;y1:i;;y3:...;l2:y2:fn;l2:y13:syntax-length;l2"
  ":y1:f;y3:...;;;;;l3:y2:ai;y3:...;l2:y4:accn;l2:y13:syntax-length;l2:y1"
  ":f;y3:...;;;;;l2:y2:mi;y3:...;;;;l2:l8:y1:_;y3:rtn;y3:cf*;y5:predn;l3:"
  "l3:y2:fn;y4:accn;y4:modn;;y3:fam;y3:...;;l2:l2:y1:f;y1:i;;y3:...;;l2:y"
  "2:ai;y3:...;;l2:y2:mi;y3:...;;;l8:y11:%25drt-unroll;y3:rtn;y3:cf*;y5:p"
  "redn;l2:y3:fam;y3:...;;l3:l2:y1:f;y1:i;;y3:...;l2:y2:fn;l2:y13:syntax-"
  "length;l2:y1:f;y3:...;;;;;l3:y2:ai;y3:...;l2:y4:accn;l2:y13:syntax-len"
  "gth;l2:y1:f;y3:...;;;;;l3:y2:mi;y3:...;l2:y4:modn;l2:y13:syntax-length"
  ";l2:y1:f;y3:...;;;;;;;",

  "S", "define-record-type",
  "l3:y12:syntax-rules;n;l2:l6:y1:_;y3:rtn;l3:y5:consn;y2:id;y3:...;;y5:p"
  "redn;py2:fn;y2:am;;y3:...;;l8:y11:%25drt-unroll;y3:rtn;l3:y5:consn;y2:"
  "id;y3:...;;y5:predn;l2:py2:fn;y2:am;;y3:...;;n;n;n;;;",

  "P", "floor/",
  "%2.1,.1Nm,.2,.2Nl,@(y6:values)[22",

  "P", "truncate/",
  "%2.1,.1Nr,.2,.2Nq,@(y6:values)[22",

  "P", "lcm",
  "%!0.0u?{'1]1}.0d,.1a,,#0.0,&1{%2.1u?{.0Na]2}.1a,.1=0,.0?{.0}{.1=0}_1?{"
  ".2d,.2Ti?{.1Ti}{f}?{'0}{'(j0.0)},:0^[32}.0,.2Ng,.3d,.2,.2,.5Nq*,:0^[42"
  "}.!0.0^_1[12",

  "C", 0,
  ",,#0#1.1,&1{%2'0,.1>?{.1,.1,:0^[22}'0,.2<?{${.2-!,.4-!,:0^[02}-!]2}.0T"
  "i?{.1Ti}{f}?{'0]2}'(j0.0)]2}.!0.1,&1{%2.1Nb,.1Nb,.2,.1=?{.0]4}.1,.1=?{"
  "${.2,.5-,'1/,.4,.7-,'1/,:0^[02},'1/,.1+]4}'1,.1+]4}.!1.0,&1{%2.0Ns~?{$"
  "{.2,'(s30:rationalize: not a real number),@(y5:error)[02}}.1Ns~?{${.3,"
  "'(s30:rationalize: not a real number),@(y5:error)[02}}.1,.1+,.2,.2-,.1"
  ",.1<?{.1,.1,:0^[42}.0,.2<?{.0,.2,:0^[42}.0]4}_2@!(y11:rationalize)",

  "P", "square",
  "%1.0,.1*]1",

  "P", "exact-integer-sqrt",
  "%1'0,#0.0,.2Gt,.1^,.1,@(y6:values)[32",

  "P", "%append",
  "%!0.0,,#0.0,&1{%1.0u?{n]1}.0du?{.0a]1}${.2d,:0^[01},.1aL6]1}.!0.0^_1[1"
  "1",

  "S", "append",
  "l7:y12:syntax-rules;n;l2:l1:y1:_;;l2:y5:quote;n;;;l2:l2:y1:_;y1:x;;y1:"
  "x;;l2:l3:y1:_;y1:x;y1:y;;l3:y8:list-cat;y1:x;y1:y;;;l2:l5:y1:_;y1:x;y1"
  ":y;y1:z;y3:...;;l3:y8:list-cat;y1:x;l4:y6:append;y1:y;y1:z;y3:...;;;;l"
  "2:y1:_;y7:%25append;;",

  "P", "%member",
  "%!2.0u?{.2,.2A2]3}.0a,.3,.3,,#0.0,&1{%3.1p?{${.3a,.3,.6[02}?{.1]3}.2,."
  "2d,.2,:0^[33}f]3}.!0.0^_1[33",

  "S", "member",
  "l5:y12:syntax-rules;n;l2:l3:y1:_;y1:v;y1:l;;l3:y4:meme;y1:v;y1:l;;;l2:"
  "py1:_;y4:args;;py7:%25member;y4:args;;;l2:y1:_;y7:%25member;;",

  "P", "%assoc",
  "%!2.0u?{.2,.2A5]3}.0a,.3,.3,,#0.0,&1{%3.1p?{${.3aa,.3,.6[02}?{.1a]3}.2"
  ",.2d,.2,:0^[33}f]3}.!0.0^_1[33",

  "S", "assoc",
  "l5:y12:syntax-rules;n;l2:l3:y1:_;y1:v;y2:al;;l3:y4:asse;y1:v;y2:al;;;l"
  "2:py1:_;y4:args;;py6:%25assoc;y4:args;;;l2:y1:_;y6:%25assoc;;",

  "P", "list-copy",
  "%1.0p?{n,.1ac,.0,.2d,,#0.3,.1,&2{%2.0p?{n,.1ac,.0,.3sd.0,.2d,:0^[32}.0"
  ",.2sd:1]2}.!0.0^_1[22}.0]1",

  "P", "list-head",
  "%2.1=0?{n]2}n,.1ac,.0,'1,.4-,.3d,,#0.0,.5,&2{%3.1=0?{:0]3}n,.1ac,.0,.4"
  "sd.0,'1,.4-,.3d,:1^[43}.!0.0^_1[33",

  "P", "%list*",
  "%!1.0,.2,,#0.0,&1{%2.1u?{.0]2}${.3d,.4a,:0^[02},.1c]2}.!0.0^_1[22",

  "S", "list*",
  "l7:y12:syntax-rules;n;l2:l2:y1:_;y1:x;;y1:x;;l2:l3:y1:_;y1:x;y1:y;;l3:"
  "y4:cons;y1:x;y1:y;;;l2:l5:y1:_;y1:x;y1:y;y1:z;y3:...;;l3:y4:cons;y1:x;"
  "l4:y5:list*;y1:y;y1:z;y3:...;;;;l2:py1:_;y4:args;;py6:%25list*;y4:args"
  ";;;l2:y1:_;y6:%25list*;;",

  "A", "cons*", "list*",

  "P", "list-diff",
  "%2.0u,.0?{.0}{.2,.2q}_1?{n]2}n,.1ac,.0,.2d,,#0.0,.4,.7,&3{%2.0u,.0?{.0"
  "}{:0,.2q}_1?{:1]2}n,.1ac,.0,.3sd.0,.2d,:2^[32}.!0.0^_1[32",

  "P", "andmap",
  "%2.1p?{${.3a,.3[01}?{.1d,.1,@(y6:andmap)[22}f]2}t]2",

  "P", "ormap",
  "%2.1p?{${.3a,.3[01},.0?{.0]3}.2d,.2,@(y5:ormap)[32}f]2",

  "P", "memp",
  "%2.1p?{${.3a,.3[01}?{.1]2}.1d,.1,@(y4:memp)[22}f]2",

  "P", "assp",
  "%2.1p?{${.3aa,.3[01}?{.1a]2}.1d,.1,@(y4:assp)[22}f]2",

  "P", "posq",
  "%2'0,.2,,#0.0,.4,&2{%2.0u?{f]2}.0a,:0q?{.1]2}'1,.2I+,.1d,:1^[22}.!0.0^"
  "_1[22",

  "P", "rassq",
  "%2.1p?{.1a,.0d,.2q?{.0]3}.2d,.2,@(y5:rassq)[32}f]2",

  "P", "string-ci->symbol",
  "%1.0SfX5]1",

  "P", "symbol-append",
  "%!0${${.4,@(y14:symbol->string),@(y5:%25map1)[02},@(y13:string-append)"
  ",@(y13:apply-to-list)[02}X5]1",

  "P", "substring->list",
  "%3.2,.2,.2S7X2]3",

  "C", 0,
  "&0{%3.2,.2,.2,@(y15:substring->list)[33}%x,&0{%2.0S3,.2,.2,@(y15:subst"
  "ring->list)[23}%x,&0{%1.0X2]1}%x,&3{|10|21|32%%}@!(y13:%25string->list"
  ")",

  "S", "string->list",
  "l5:y12:syntax-rules;n;l2:l2:y1:_;y1:x;;l2:y14:%25string->list1;y1:x;;;"
  "l2:py1:_;y1:r;;py13:%25string->list;y1:r;;;l2:y1:_;y13:%25string->list"
  ";;",

  "P", "substring-copy!",
  "%5.1,.1S3I-,.4I+,.5In,.0,.5I<?{.0,.5,.5S7,.3,.3S6]6}]6",

  "C", 0,
  "&0{%5.4,.4,.4,.4,.4,@(y15:substring-copy!)[55}%x,&0{%4.2S3,.4,.4,.4,.4"
  ",@(y15:substring-copy!)[45}%x,&0{%3.2S3,'0,.4,.4,.4,@(y15:substring-co"
  "py!)[35}%x,&3{|30|41|52%%}@!(y12:string-copy!)",

  "C", 0,
  "&0{%3.2,.2,.2S7]3}%x,&0{%2.0S3,.2,.2S7]2}%x,&0{%1.0S3,'0,.2S7]1}%x,&3{"
  "|10|21|32%%}@!(y11:string-copy)",

  "P", "substring-fill!",
  "%4.3,.3I<?{.1,.3,.5I-S2,.3,.2S6]4}]4",

  "C", 0,
  "&0{%4.3,.3,.3,.3,@(y15:substring-fill!)[44}%x,&0{%3.0S3,.3,.3,.3,@(y15"
  ":substring-fill!)[34}%x,&0{%2.0S3,'0,.3,.3,@(y15:substring-fill!)[24}%"
  "x,&3{|20|31|42%%}@!(y12:string-fill!)",

  "P", "substring->vector",
  "%3${.4,.4,.4,@(y15:substring->list)[03}X1]3",

  "C", 0,
  "&0{%3.2,.2,.2,@(y17:substring->vector)[33}%x,&0{%2.0S3,.2,.2,@(y17:sub"
  "string->vector)[23}%x,&0{%1.0S3,'0,.2,@(y17:substring->vector)[13}%x,&"
  "3{|10|21|32%%}@!(y14:string->vector)",

  "P", "string-trim-whitespace",
  "%1.0S3,'0,,#0.3,.1,&2{%2.1,.1<?{.0,:1S4C1}{f}?{.1,'1,.2+,:0^[22}.1,,#0"
  ".2,:1,.5,.3,&4{%1:3,.1>?{'1,.1-,:2S4C1}{f}?{'1,.1-,:0^[11}'0,:3=?{:1,."
  "1=}{f}?{:2]1}.0,:3,:2S7]1}.!0.0^_1[21}.!0.0^_1[12",

  "P", "subvector->list",
  "%3n,'1,.4I-,,#0.3,.1,.6,&3{%2:0,.1I<?{.1]2}.1,.1,:2V4c,'1,.2I-,:1^[22}"
  ".!0.0^_1[32",

  "C", 0,
  "&0{%3.2,.2,.2,@(y15:subvector->list)[33}%x,&0{%2.0V3,.2,.2,@(y15:subve"
  "ctor->list)[23}%x,&0{%1.0X0]1}%x,&3{|10|21|32%%}@!(y13:%25vector->list"
  ")",

  "S", "vector->list",
  "l5:y12:syntax-rules;n;l2:l2:y1:_;y1:x;;l2:y14:%25vector->list1;y1:x;;;"
  "l2:py1:_;y1:r;;py13:%25vector->list;y1:r;;;l2:y1:_;y13:%25vector->list"
  ";;",

  "P", "subvector-copy!",
  "%5.1,.1V3I-,.4I+,.5In,.4,.3I>!?{.4,.3,,#0.0,.5,.8,.6,&4{%2:0,.2I<!?{]2"
  "}.1,:1V4,.1,:2V5'1,.2I+,'1,.2I+,:3^[22}.!0.0^_1[62}'1,.1I-,'1,.6,.8I-I"
  "-,.4I+,,#0.0,.5,.8,.(i10),&4{%2:0,.2I<?{]2}.1,:1V4,.1,:2V5'1,.2I-,'1,."
  "2I-,:3^[22}.!0.0^_1[62",

  "C", 0,
  "&0{%5.4,.4,.4,.4,.4,@(y15:subvector-copy!)[55}%x,&0{%4.2V3,.4,.4,.4,.4"
  ",@(y15:subvector-copy!)[45}%x,&0{%3.2V3,'0,.4,.4,.4,@(y15:subvector-co"
  "py!)[35}%x,&3{|30|41|52%%}@!(y12:vector-copy!)",

  "P", "subvector",
  "%3f,.2,.4I-V2,${.5,.5,.5,'0,.6,@(y15:subvector-copy!)[05}.0]4",

  "C", 0,
  "&0{%3.2,.2,.2,@(y9:subvector)[33}%x,&0{%2.0V3,.2,.2,@(y9:subvector)[23"
  "}%x,&0{%1.0V3,'0,.2,@(y9:subvector)[13}%x,&3{|10|21|32%%}@!(y11:vector"
  "-copy)",

  "P", "subvector-fill!",
  "%4.2,,#0.0,.3,.5,.8,&4{%1:0,.1I<!?{]1}:1,.1,:2V5'1,.1I+,:3^[11}.!0.0^_"
  "1[41",

  "C", 0,
  "&0{%4.3,.3,.3,.3,@(y15:subvector-fill!)[44}%x,&0{%3.0V3,.3,.3,.3,@(y15"
  ":subvector-fill!)[34}%x,&0{%2.0V3,'0,.3,.3,@(y15:subvector-fill!)[24}%"
  "x,&3{|20|31|42%%}@!(y12:vector-fill!)",

  "P", "subvector->string",
  "%3${.4,.4,.4,@(y15:subvector->list)[03}X3]3",

  "C", 0,
  "&0{%3.2,.2,.2,@(y17:subvector->string)[33}%x,&0{%2.0V3,.2,.2,@(y17:sub"
  "vector->string)[23}%x,&0{%1.0V3,'0,.2,@(y17:subvector->string)[13}%x,&"
  "3{|10|21|32%%}@!(y14:vector->string)",

  "P", "subbytevector->list",
  "%3n,'1,.4I-,,#0.3,.1,.6,&3{%2:0,.1I<?{.1]2}.1,.1,:2B4c,'1,.2I-,:1^[22}"
  ".!0.0^_1[32",

  "C", 0,
  "&0{%3.2,.2,.2,@(y19:subbytevector->list)[33}%x,&0{%2.0B3,.2,.2,@(y19:s"
  "ubbytevector->list)[23}%x,&0{%1.0B3,'0,.2,@(y19:subbytevector->list)[1"
  "3}%x,&3{|10|21|32%%}@!(y16:bytevector->list)",

  "P", "subbytevector-copy!",
  "%5.1,.1B3I-,.4I+,.5In,.4,.3I>!?{.4,.3,,#0.0,.5,.8,.6,&4{%2:0,.2I<!?{]2"
  "}.1,:1B4,.1,:2B5'1,.2I+,'1,.2I+,:3^[22}.!0.0^_1[62}'1,.1I-,'1,.6,.8I-I"
  "-,.4I+,,#0.0,.5,.8,.(i10),&4{%2:0,.2I<?{]2}.1,:1B4,.1,:2B5'1,.2I-,'1,."
  "2I-,:3^[22}.!0.0^_1[62",

  "C", 0,
  "&0{%5.4,.4,.4,.4,.4,@(y19:subbytevector-copy!)[55}%x,&0{%4.2B3,.4,.4,."
  "4,.4,@(y19:subbytevector-copy!)[45}%x,&0{%3.2B3,'0,.4,.4,.4,@(y19:subb"
  "ytevector-copy!)[35}%x,&3{|30|41|52%%}@!(y16:bytevector-copy!)",

  "C", 0,
  "&0{%3.2,.2,.2B7]3}%x,&0{%2.0B3,.2,.2B7]2}%x,&0{%1.0B3,'0,.2B7]1}%x,&3{"
  "|10|21|32%%}@!(y15:bytevector-copy)",

  "P", "subbytevector-fill!",
  "%4.2,,#0.0,.3,.5,.8,&4{%1:0,.1I<!?{]1}:1,.1,:2B5'1,.1I+,:3^[11}.!0.0^_"
  "1[41",

  "C", 0,
  "&0{%4.3,.3,.3,.3,@(y19:subbytevector-fill!)[44}%x,&0{%3.0B3,.3,.3,.3,@"
  "(y19:subbytevector-fill!)[34}%x,&0{%2.0B3,'0,.3,.3,@(y19:subbytevector"
  "-fill!)[24}%x,&3{|20|31|42%%}@!(y16:bytevector-fill!)",

  "C", 0,
  "&0{%3.2,.2,.2B9]3}%x,&0{%2.0B3,.2,.2B9]2}%x,&0{%1.0B3,'0,.2B9]1}%x,&3{"
  "|10|21|32%%}@!(y12:utf8->string)",

  "C", 0,
  "&0{%3.2,.2,.2S9]3}%x,&0{%2.0S3,.2,.2S9]2}%x,&0{%1.0S3,'0,.2S9]1}%x,&3{"
  "|10|21|32%%}@!(y12:string->utf8)",

  "P", "%apply",
  "%!2${.2,.5,,#0.0,&1{%2.1u?{.0]2}${.3d,.4a,:0^[02},.1c]2}.!0.0^_1[02},."
  "2,@(y13:apply-to-list)[32",

  "S", "apply",
  "l6:y12:syntax-rules;n;l2:l3:y1:_;y1:p;y1:l;;l3:y13:apply-to-list;y1:p;"
  "y1:l;;;l2:l6:y1:_;y1:p;y1:a;y1:b;y3:...;y1:l;;l3:y13:apply-to-list;y1:"
  "p;l5:y5:list*;y1:a;y1:b;y3:...;y1:l;;;;l2:py1:_;y4:args;;py6:%25apply;"
  "y4:args;;;l2:y1:_;y6:%25apply;;",

  "P", "%call/cc",
  "%1k1,.0,.2[21",

  "S", "call/cc",
  "l5:y12:syntax-rules;n;l2:l2:y1:_;y1:p;;l3:y5:letcc;y1:k;l2:y1:p;y1:k;;"
  ";;l2:py1:_;y4:args;;py8:%25call/cc;y4:args;;;l2:y1:_;y8:%25call/cc;;",

  "A", "call-with-current-continuation", "call/cc",

  "P", "%map1",
  "%2n,.2,,#0.0,.4,&2{%2.0p?{.1,${.3a,:0[01}c,.1d,:1^[22}.1A8]2}.!0.0^_1["
  "22",

  "P", "%map2",
  "%3n,.3,.3,,#0.0,.5,&2{%3.0p?{.1p}{f}?{.2,${.4a,.4a,:0[02}c,.2d,.2d,:1^"
  "[33}.2A8]3}.!0.0^_1[33",

  "P", "%map",
  "%!2.0u?{.2,.2,@(y5:%25map1)[32}.0du?{.0a,.3,.3,@(y5:%25map2)[33}n,.1,."
  "4c,,#0.0,.5,&2{%2${.2,,#0.0,&1{%1.0u,.0?{.0]2}.1ap?{.1d,:0^[21}f]2}.!0"
  ".0^_1[01}?{.1,${${.5,@(y3:car),@(y5:%25map1)[02},:0,@(y13:apply-to-lis"
  "t)[02}c,${.3,@(y3:cdr),@(y5:%25map1)[02},:1^[22}.1A8]2}.!0.0^_1[32",

  "S", "map",
  "l6:y12:syntax-rules;n;l2:l3:y1:_;y1:p;y1:l;;l3:y5:%25map1;y1:p;y1:l;;;"
  "l2:l4:y1:_;y1:p;y2:l1;y2:l2;;l4:y5:%25map2;y1:p;y2:l1;y2:l2;;;l2:py1:_"
  ";y4:args;;py4:%25map;y4:args;;;l2:y1:_;y4:%25map;;",

  "P", "%for-each1",
  "%2.1,,#0.2,.1,&2{%1.0p?{${.2a,:1[01}.0d,:0^[11}]1}.!0.0^_1[21",

  "P", "%for-each2",
  "%3.2,.2,,#0.3,.1,&2{%2.0p?{.1p}{f}?{${.3a,.3a,:1[02}.1d,.1d,:0^[22}]2}"
  ".!0.0^_1[32",

  "P", "%for-each",
  "%!2.0u?{.2,.2,@(y10:%25for-each1)[32}.0du?{.0a,.3,.3,@(y10:%25for-each"
  "2)[33}.0,.3c,,#0.3,.1,&2{%1${.2,,#0.0,&1{%1.0u,.0?{.0]2}.1ap?{.1d,:0^["
  "21}f]2}.!0.0^_1[01}?{${${.4,@(y3:car),@(y5:%25map1)[02},:1,@(y13:apply"
  "-to-list)[02}${.2,@(y3:cdr),@(y5:%25map1)[02},:0^[11}]1}.!0.0^_1[31",

  "S", "for-each",
  "l6:y12:syntax-rules;n;l2:l3:y1:_;y1:p;y1:l;;l3:y10:%25for-each1;y1:p;y"
  "1:l;;;l2:l4:y1:_;y1:p;y2:l1;y2:l2;;l4:y10:%25for-each2;y1:p;y2:l1;y2:l"
  "2;;;l2:py1:_;y4:args;;py9:%25for-each;y4:args;;;l2:y1:_;y9:%25for-each"
  ";;",

  "P", "string-map",
  "%!2.0u?{${.4X2,.4,@(y5:%25map1)[02}X3]3}${${.4,.7c,@(y13:%25string->li"
  "st),@(y5:%25map1)[02},.4c,@(y4:%25map),@(y13:apply-to-list)[02}X3]3",

  "P", "vector-map",
  "%!2.0u?{.2V3,f,.1V2,'0,,#0.0,.3,.8,.8,.7,&5{%1:0,.1I<!?{:3,Va1]1}${.2,"
  ":2V4,:1[01},.1,:3V5'1,.1I+,:4^[11}.!0.0^_1[51}${${.4,.7c,@(y13:%25vect"
  "or->list),@(y5:%25map1)[02},.4c,@(y4:%25map),@(y13:apply-to-list)[02}X"
  "1]3",

  "P", "string-for-each",
  "%!2.0u?{.2X2,.2,@(y10:%25for-each1)[32}${.2,.5c,@(y13:%25string->list)"
  ",@(y5:%25map1)[02},.2c,@(y9:%25for-each),@(y13:apply-to-list)[32",

  "P", "vector-for-each",
  "%!2.0u?{.2V3,'0,,#0.0,.5,.7,.5,&4{%1:0,.1I<!?{]1}${.2,:1V4,:2[01}'1,.1"
  "I+,:3^[11}.!0.0^_1[41}${.2,.5c,@(y13:%25vector->list),@(y5:%25map1)[02"
  "},.2c,@(y9:%25for-each),@(y13:apply-to-list)[32",

  "P", "abort",
  "%0tZ8]0",

  "C", 0,
  "${&0{%0'1Z9]0},@(y14:make-parameter)[01}@!(y21:current-reset-handler)",

  "P", "reset",
  "%0${@(y21:current-reset-handler)[00}[00",

  "P", "failure-object-message",
  "%1'3,.1Ul-,.1Ur]1",

  "P", "failure-object-irritants",
  "%1.0Ul,'4,.1-,.2Ur,n,'0,,#0.4,.6,.2,.6,&4{%2:0,.1<!?{.1]2}.1,.1,'5,:3-"
  "-,:2Urc,'1,.2+,:1^[22}.!0.0^_1[32",

  "P", "failure-message-string",
  "%2.1u?{.0]2}.0,'(s18:argument is not a ),Sa2]2",

  "P", "write-irritant",
  "%2.0Uf?{${.2,@(y24:failure-object-irritants)[01},${.4,'(s10:#<failure "
  "),@(y12:write-string)[02}.2,${.3,${.7,@(y22:failure-object-message)[01"
  "},@(y22:failure-message-string)[02}W5${.2,.5,&1{%1:0,'(c )W0:0,.1W5]1}"
  ",@(y10:%25for-each1)[02}.2,'(c>)W0]3}.1,.1W5]2",

  "P", "print-error-message",
  "%3,,,#0#1#2.1,&1{%2.0p?{.0a~?{${.3,'(s2:: ),@(y12:write-string)[02}.1,"
  ".1d,:0^[22}.0aY0?{${.3,'(s4: in ),@(y12:write-string)[02}.1,.1aW5${.3,"
  "'(s2:: ),@(y12:write-string)[02}.1,.1d,:0^[22}${.3,'(s2:: ),@(y12:writ"
  "e-string)[02}.1,.1,:0^[22}]2}.!0.2,&1{%2.0p?{.0aS0?{.1,.1aW4.1,.1d,:0^"
  "[22}${.3,.3a,@(y14:write-irritant)[02}.1,.1d,:0^[22}]2}.!1.2,&1{%2.0p?"
  "{.1,'(c )W0${.3,.3a,@(y14:write-irritant)[02}.1,.1d,:0^[22}]2}.!2.3S0,"
  ".0?{.0}{.4Y0}_1?{.5,.4W4}{${.7,'(s5:Error),@(y12:write-string)[02}}${."
  "7,.7,.4^[02}.5W6]6",

  "C", 0,
  "f@!(y20:*debugger-available*)",

  "P", "set-debugger-available!",
  "%1.0?{t}{f}@!(y20:*debugger-available*)]1",

  "C", 0,
  "f@!(y12:*last-error*)",

  "P", "set-last-error!",
  "%1.0@!(y12:*last-error*)]1",

  "P", "clear-last-error!",
  "%0f@!(y12:*last-error*)]0",

  "P", "%no-debugger",
  "%!0Pe,${.2,'(s45:Error: (skint debug) library is not available),@(y12:"
  "write-string)[02}.0W6_1Y9]1",

  "C", 0,
  "${@(y12:%25no-debugger),@(y14:make-parameter)[01}@!(y16:current-debugg"
  "er)",

  "P", "debug",
  "%0@(y12:*last-error*),${@(y16:current-debugger)[00}[01",

  "P", "note-error!",
  "%1@(y20:*debugger-available*)?{.0Uf?{.0}{.0,${k0,.0_3}c},@(y15:set-las"
  "t-error!)[11}]1",

  "P", "print-debugger-hint",
  "%1@(y20:*debugger-available*)?{${.2,'(s31:Type ,db to enter the debugg"
  "er.),@(y12:write-string)[02}.0W6]1}]1",

  "P", "simple-error",
  "%!0Pe,.0W6${.2,.4,'(s5:Error),@(y19:print-error-message)[03}${.2,@(y19"
  ":print-debugger-hint)[01}@(y5:reset)[20",

  "P", "assertion-violation",
  "%!0Pe,.0W6${.2,.4,'(s19:Assertion violation),@(y19:print-error-message"
  ")[03}@(y5:reset)[20",

  "C", 0,
  "${'(l3:y4:kind;y7:message;y9:irritants;),'(y14:<error-object>),@(y15:n"
  "ew-record-type)[02}@!(y14:<error-object>)",

  "P", "error-object",
  "%3f,'3,@(y14:<error-object>)O2,.1,'0,.2O5.2,'1,.2O5.3,'2,.2O5.0]4",

  "P", "error-object?",
  "%1@(y14:<error-object>),.1O0]1",

  "P", "error-object-kind",
  "%1'0,.1O4]1",

  "P", "error-object-message",
  "%1'1,.1O4]1",

  "P", "error-object-irritants",
  "%1'2,.1O4]1",

  "P", "error",
  "%!1${.2,.4,f,@(y12:error-object)[03},@(y5:raise)[21",

  "P", "print-failure",
  "%2${.2,@(y24:failure-object-irritants)[01},${.3,@(y22:failure-object-m"
  "essage)[01},.3,.2,.3u?{${.5,.5,@(y22:failure-message-string)[02}}{'(s1"
  "::),${.6,.6,@(y22:failure-message-string)[02},Sa2}c,fc,'(s7:Failure),@"
  "(y19:print-error-message)[43",

  "P", "simple-failure",
  "%1Pe,.0W6${.2,.4,@(y13:print-failure)[02}${.2,@(y19:print-debugger-hin"
  "t)[01}@(y5:reset)[20",

  "C", 0,
  "${,#0&0{%1${.2,@(y11:note-error!)[01}${.2,@(y13:error-object?)[01}?{${"
  ".2,@(y22:error-object-irritants)[01},${.3,@(y20:error-object-message)["
  "01}c,${.3,@(y17:error-object-kind)[01}c,@(y12:simple-error),@(y13:appl"
  "y-to-list)[12}.0Uf?{.0,@(y14:simple-failure)[11}.0,'(s19:unhandled exc"
  "eption),f,@(y12:simple-error)[13}%x,.1,&1{%0:0^]0}%x,&2{|00|11%%}.!0.0"
  "^_1,@(y14:make-parameter)[01}@!(y25:current-exception-handler)",

  "P", "with-exception-handler",
  "%2${@(y25:current-exception-handler)[00},@(y25:current-exception-handl"
  "er),.0,.1c_1,${f,.5,&1{%1.0,:0[11}%x,.5,&1{%0:0]0}%x,&2{|00|11%%},.4a["
  "02},.1,&1{%0:0,@(y14:%25unbind-param!)[01},.5,&1{%0:0[00},.2,.4,&2{%0:"
  "1,:0,@(y12:%25bind-param!)[02},@(y12:dynamic-wind)[53",

  "P", "raise",
  "%1${@(y25:current-exception-handler)[00},@(y25:current-exception-handl"
  "er),.0,.1c_1,${f,${.6[00},.4a[02},.1,&1{%0:0,@(y14:%25unbind-param!)[0"
  "1},.3,.5,&2{%0${:0,:1[01}${:0,:1,l2,'(s26:exception handler returned),"
  "'(y5:raise),@(y12:error-object)[03},@(y5:raise)[01},.2,.4,&2{%0:1,:0,@"
  "(y12:%25bind-param!)[02},@(y12:dynamic-wind)[43",

  "P", "%default-failure-handler",
  "%1&0{%0@(y24:%25default-failure-handler)Zv]0},.1,&1{%0:0,@(y5:raise)[0"
  "1},&0{%0f]0},@(y12:dynamic-wind)[13",

  "C", 0,
  "@(y24:%25default-failure-handler)Zv",

  "P", "raise-continuable",
  "%1${@(y25:current-exception-handler)[00},@(y25:current-exception-handl"
  "er),.0,.1c_1,${f,${.6[00},.4a[02},.1,&1{%0:0,@(y14:%25unbind-param!)[0"
  "1},.4,.4,&2{%0:1,:0[01},.2,.4,&2{%0:1,:0,@(y12:%25bind-param!)[02},@(y"
  "12:dynamic-wind)[43",

  "S", "%guard-aux",
  "l9:y12:syntax-rules;l2:y4:else;y2:=>;;l2:l3:y1:_;y7:reraise;l4:y4:else"
  ";y7:result1;y7:result2;y3:...;;;l4:y4:body;y7:result1;y7:result2;y3:.."
  ".;;;l2:l3:y1:_;y7:reraise;l3:y4:test;y2:=>;y6:result;;;l3:y3:let;l1:l2"
  ":y4:temp;y4:test;;;l4:y2:if;y4:temp;l2:y6:result;y4:temp;;y7:reraise;;"
  ";;l2:l6:y1:_;y7:reraise;l3:y4:test;y2:=>;y6:result;;y7:clause1;y7:clau"
  "se2;y3:...;;l3:y3:let;l1:l2:y4:temp;y4:test;;;l4:y2:if;y4:temp;l2:y6:r"
  "esult;y4:temp;;l5:y10:%25guard-aux;y7:reraise;y7:clause1;y7:clause2;y3"
  ":...;;;;;l2:l3:y1:_;y7:reraise;l1:y4:test;;;l3:y2:or;y4:test;y7:rerais"
  "e;;;l2:l6:y1:_;y7:reraise;l1:y4:test;;y7:clause1;y7:clause2;y3:...;;l3"
  ":y3:let;l1:l2:y4:temp;y4:test;;;l4:y2:if;y4:temp;y4:temp;l5:y10:%25gua"
  "rd-aux;y7:reraise;y7:clause1;y7:clause2;y3:...;;;;;l2:l3:y1:_;y7:rerai"
  "se;l4:y4:test;y7:result1;y7:result2;y3:...;;;l4:y2:if;y4:test;l4:y4:bo"
  "dy;y7:result1;y7:result2;y3:...;;y7:reraise;;;l2:l6:y1:_;y7:reraise;l4"
  ":y4:test;y7:result1;y7:result2;y3:...;;y7:clause1;y7:clause2;y3:...;;l"
  "4:y2:if;y4:test;l4:y4:body;y7:result1;y7:result2;y3:...;;l5:y10:%25gua"
  "rd-aux;y7:reraise;y7:clause1;y7:clause2;y3:...;;;;",

  "S", "guard",
  "l3:y12:syntax-rules;n;l2:l5:y5:guard;l3:y3:var;y6:clause;y3:...;;y2:e1"
  ";y2:e2;y3:...;;l1:l2:y7:call/cc;l3:y6:lambda;l1:y7:guard-k;;l3:y22:wit"
  "h-exception-handler;l3:y6:lambda;l1:y9:condition;;l1:l2:y7:call/cc;l3:"
  "y6:lambda;l1:y9:handler-k;;l2:y7:guard-k;l3:y6:lambda;n;l3:y3:let;l1:l"
  "2:y3:var;y9:condition;;;l4:y10:%25guard-aux;l2:y9:handler-k;l3:y6:lamb"
  "da;n;l2:y17:raise-continuable;y9:condition;;;;y6:clause;y3:...;;;;;;;;"
  ";l3:y6:lambda;n;l3:y16:call-with-values;l5:y6:lambda;n;y2:e1;y2:e2;y3:"
  "...;;l3:y6:lambda;y4:args;l2:y7:guard-k;l3:y6:lambda;n;l3:y5:apply;y6:"
  "values;y4:args;;;;;;;;;;;;",

  "P", "read-error",
  "%!2#2,,,,#0#1#2#3f.!0f.!1f.!2f.!3.3,.3,.3,.3,.9P80?{${.5^,.5^,.(i10)^,"
  ".8^S3,.7^,.7^,'(s21:~a:~a:~a: ~a~%25~a~%25~a^),@(y6:format)[07}.!6}{.5"
  "P09?{${.8^,'(s5:-: ~a),@(y6:format)[02}.!6}{f}}${.6,.9^,'(y4:read),@(y"
  "12:error-object)[03},@(y5:raise)[71",

  "P", "read-error?",
  "%1${.2,@(y13:error-object?)[01}?{'(y4:read),${.3,@(y17:error-object-ki"
  "nd)[01}q]1}f]1",

  "P", "file-error",
  "%!1${.2,.4,'(y4:file),@(y12:error-object)[03},@(y5:raise)[21",

  "P", "file-error?",
  "%1${.2,@(y13:error-object?)[01}?{'(y4:file),${.3,@(y17:error-object-ki"
  "nd)[01}q]1}f]1",

  "P", "port?",
  "%1'(i15),.1PpI0]1",

  "P", "textual-port?",
  "%1'8,'8,.2Ppv]1",

  "P", "binary-port?",
  "%1'4,'4,.2Ppv]1",

  "C", 0,
  "&0{%2.1?{.0Zv]2}.0]2}%x,&0{%1.0Zv]1}%x,&0{%0Zr]0}%x,&3{|00|11|22%%}@!("
  "y34:%25current-failure-handler-parameter)",

  "S", "current-failure-handler",
  "l6:y12:syntax-rules;n;l2:l1:y1:_;;l1:y16:%25failure-handler;;;l2:l2:y1"
  ":_;y1:p;;l2:y21:%25set-failure-handler!;y1:p;;;l2:py1:_;y1:r;;py34:%25"
  "current-failure-handler-parameter;y1:r;;;l2:y1:_;y34:%25current-failur"
  "e-handler-parameter;;",

  "C", 0,
  "&0{%2.1?{.0Psi]2}.0]2}%x,&0{%1.0Psi]1}%x,&0{%0Pi]0}%x,&3{|00|11|22%%}@"
  "!(y29:%25current-input-port-parameter)",

  "S", "current-input-port",
  "l6:y12:syntax-rules;n;l2:l1:y1:_;;l1:y19:%25current-input-port;;;l2:l2"
  ":y1:_;y1:p;;l2:y24:%25set-current-input-port!;y1:p;;;l2:py1:_;y1:r;;py"
  "29:%25current-input-port-parameter;y1:r;;;l2:y1:_;y29:%25current-input"
  "-port-parameter;;",

  "C", 0,
  "&0{%2.1?{.0Pso]2}.0]2}%x,&0{%1.0Pso]1}%x,&0{%0Po]0}%x,&3{|00|11|22%%}@"
  "!(y30:%25current-output-port-parameter)",

  "S", "current-output-port",
  "l6:y12:syntax-rules;n;l2:l1:y1:_;;l1:y20:%25current-output-port;;;l2:l"
  "2:y1:_;y1:p;;l2:y25:%25set-current-output-port!;y1:p;;;l2:py1:_;y1:r;;"
  "py30:%25current-output-port-parameter;y1:r;;;l2:y1:_;y30:%25current-ou"
  "tput-port-parameter;;",

  "C", 0,
  "&0{%2.1?{.0Pse]2}.0]2}%x,&0{%1.0Pse]1}%x,&0{%0Pe]0}%x,&3{|00|11|22%%}@"
  "!(y29:%25current-error-port-parameter)",

  "S", "current-error-port",
  "l6:y12:syntax-rules;n;l2:l1:y1:_;;l1:y19:%25current-error-port;;;l2:l2"
  ":y1:_;y1:p;;l2:y24:%25set-current-error-port!;y1:p;;;l2:py1:_;y1:r;;py"
  "29:%25current-error-port-parameter;y1:r;;;l2:y1:_;y29:%25current-error"
  "-port-parameter;;",

  "P", "open-input-file",
  "%1.0P40,.0?{.0]2}.1,'(s22:cannot open input file),@(y10:file-error)[22",

  "P", "open-output-file",
  "%1.0P41,.0?{.0]2}.1,'(s23:cannot open output file),@(y10:file-error)[2"
  "2",

  "P", "open-binary-input-file",
  "%1.0P42,.0?{.0]2}.1,'(s29:cannot open binary input file),@(y10:file-er"
  "ror)[22",

  "P", "open-binary-output-file",
  "%1.0P43,.0?{.0]2}.1,'(s30:cannot open binary output file),@(y10:file-e"
  "rror)[22",

  "P", "close-port",
  "%1.0P00?{.0P60}.0P01?{.0P61]1}]1",

  "P", "call-with-port",
  "%2.0,&1{%!0${:0,@(y10:close-port)[01}.0,@(y6:values),@(y13:apply-to-li"
  "st)[12},.1,.3,&2{%0:1,:0[01},@(y16:call-with-values)[22",

  "P", "call-with-input-file",
  "%2.1,${.3,@(y15:open-input-file)[01},@(y14:call-with-port)[22",

  "P", "call-with-output-file",
  "%2.1,${.3,@(y16:open-output-file)[01},@(y14:call-with-port)[22",

  "P", "with-input-from-port",
  "%2@(y29:%25current-input-port-parameter),.0,.1c_1,${f,.4,.4a[02},.1,&1"
  "{%0:0,@(y14:%25unbind-param!)[01},.4,&1{%0:0[00},.2,.4,&2{%0:1,:0,@(y1"
  "2:%25bind-param!)[02},@(y12:dynamic-wind)[43",

  "P", "with-output-to-port",
  "%2@(y30:%25current-output-port-parameter),.0,.1c_1,${f,.4,.4a[02},.1,&"
  "1{%0:0,@(y14:%25unbind-param!)[01},.4,&1{%0:0[00},.2,.4,&2{%0:1,:0,@(y"
  "12:%25bind-param!)[02},@(y12:dynamic-wind)[43",

  "P", "with-input-from-file",
  "%2.1,&1{%1:0,.1,@(y20:with-input-from-port)[12},.1,@(y20:call-with-inp"
  "ut-file)[22",

  "P", "with-output-to-file",
  "%2.1,&1{%1:0,.1,@(y19:with-output-to-port)[12},.1,@(y21:call-with-outp"
  "ut-file)[22",

  "P", "read-substring!",
  "%4${.5,.4,.6I-,'0Ix,@(y14:read-substring)[02},.0R8?{.0]5}.0,.3,.3S6.0S"
  "3]5",

  "P", "read-substring",
  "%2n,'0,,#0.4,.1,.5,&3{%2:0,.1I<!?{.1A9X3]2}:2R0,.0R8~?{.2,.1c,'1,.3I+,"
  ":1^[32}'0,.2I=?{.0]3}.2A9X3]3}.!0.0^_1[22",

  "C", 0,
  "&0{%4.1,.4,.4,.3,@(y15:read-substring!)[44}%x,&0{%3.1,.1S3,.4,.3,@(y15"
  ":read-substring!)[34}%x,&0{%2.1,.1S3,'0,.3,@(y15:read-substring!)[24}%"
  "x,&0{%1Pi,.1S3,'0,.3,@(y15:read-substring!)[14}%x,&4{|10|21|32|43%%}@!"
  "(y12:read-string!)",

  "C", 0,
  "&0{%2.1,.1,@(y14:read-substring)[22}%x,&0{%1Pi,.1,@(y14:read-substring"
  ")[12}%x,&2{|10|21%%}@!(y11:read-string)",

  "P", "read-subbytevector!",
  "%4.1,,#0.5,.4,.4,.3,.8,&5{%1:0,.1I<!?{:3,.1I-]1}:4R3,.0R8?{:3,.2I=?{.0"
  "]2}:3,.2I-]2}.0,.2,:2B5'1,.2I+,:1^[21}.!0.0^_1[41",

  "P", "read-subbytevector",
  "%2'0,.1B2,${.4,.4,'0,.5,@(y19:read-subbytevector!)[04},.0R8?{.0]4}.2,."
  "1I=?{.1]4}.0,'0,.3B7]4",

  "C", 0,
  "&0{%4.1,.4,.4,.3,@(y19:read-subbytevector!)[44}%x,&0{%3.1,.1B3,.4,.3,@"
  "(y19:read-subbytevector!)[34}%x,&0{%2.1,.1B3,'0,.3,@(y19:read-subbytev"
  "ector!)[24}%x,&0{%1Pi,.1B3,'0,.3,@(y19:read-subbytevector!)[14}%x,&4{|"
  "10|21|32|43%%}@!(y16:read-bytevector!)",

  "C", 0,
  "&0{%2.1,.1,@(y18:read-subbytevector)[22}%x,&0{%1Pi,.1,@(y18:read-subby"
  "tevector)[12}%x,&2{|10|21%%}@!(y15:read-bytevector)",

  "P", "symbol-downcase",
  "%1.0Y0?{.0X4SdX5]1}.0]1",

  "P", "%read",
  "%3,,,,,,,,,,,,,,,,,,,,,,,,#0#1#2#3#4#5#6#7#8#9#(i10)#(i11)#(i12)#(i13)"
  "#(i14)#(i15)#(i16)#(i17)#(i18)#(i19)#(i20)#(i21)#(i22)#(i23).(i26)?{.("
  "i26)}{.(i24)P78}.!0f.!1.1,&1{%1:0^~?{f,l1:!0}.0,:0^,,#0.0,&1{%2.1u?{.0"
  "]2}.0d,.2aA4,.0?{.2d,.1d,:0^[32}f,l1,.2d,.1,.5acc,.3sd.3d,.1,:0^[42}.!"
  "0.0^_1[12}.!2&0{%1.0,&1{%0:0z]0}]1}.!3&0{%1.0K0]1}.!4.5,&1{%1.0K0?{${."
  "2[00},:0^[11}.0]1}.!5.5,.7,&2{%1.0p?{.0aK0?{${.2a,:1^[01},.1sa}{${.2a,"
  ":0^[01}}.0dK0?{${.2d,:1^[01},.1sd]1}.0d,:0^[11}.0V0?{'0,,#0.2,:1,:0,.3"
  ",&4{%1:3V3,.1I<?{.0,:3V4,.0K0?{${.2,:2^[01},.2,:3V5}{${.2,:1^[01}}_1'1"
  ",.1I+,:0^[11}]1}.!0.0^_1[11}.0Y2?{.0zK0?{${.2z,:1^[01},.1sz]1}.0z,:0^["
  "11}f]1}.!6.6,&1{%1${.2,:0^[01}.0]1}.!7@(y11:opt-unicode)?{'(i1114111)}"
  "{'(i255)}.!8@(y11:opt-unicode)?{'6}{'2}.!9f.!(i10)f.!(i11)f.!(i12)f.!("
  "i13)'(y12:reader-token),l1,.0.!(i11)'(s17:right parenthesis),.1c.!(i12"
  ")'(s13:right bracket),.1c.!(i13)'(s5:%22 . %22),.1c.!(i14)_1.(i10),&1{"
  "%1.0p?{:0^,.1aq]1}f]1}.!(i14)&0{%1.0X8,'(i48),.1<!?{'(i57),.1>!}{f},.0"
  "?{.0]3}'(i65),.2<!?{'(i70),.2>!}{f},.0?{.0]4}'(i97),.3<!?{'(i102),.3>!"
  "]4}f]4}.!(i15)&0{%1.0R8,.0?{.0]2}.1C1,.0?{.0]3}'(c)),.3C=,.0?{.0]4}'(c"
  "(),.4C=,.0?{.0]5}'(c]),.5C=,.0?{.0]6}'(c[),.6C=,.0?{.0]7}'(c%22),.7C=,"
  ".0?{.0]8}'(c|),.8C=,.0?{.0]9}'(c;),.9C=]9}.!(i16).(i19),.(i15),&2{%1${"
  ".2,:1^[01},.0R8?{'(s22:unexpected end of file),.2,@(y10:read-error)[22"
  "}${.2,:0^[01}?{.0d,'(s17:unexpected token:),.3,@(y10:read-error)[23}.0"
  "]2}.!(i17).(i17),&1{%1'(c ),.1R1v?{${.2R6,@(y22:string-trim-whitespace"
  ")[01}X5]1}.0,:0^[11}.!(i18).0,.(i13),.(i15),.(i25),.(i22),.(i26),.(i25"
  "),.(i18),.(i28),.(i32),.(i26),.(i13),.(i15),.(i30),.(i39),&(i15){%1.0,"
  ":(i14)^Ra,.0C0~?{.0]2}'(c(),.1C=?{t,:7^,.3,.3,:6^[24}'(c)),.1C=?{:7^]2"
  "}'(c[),.1C=?{t,:(i13)^,.3,.3,:6^[24}'(c]),.1C=?{:(i13)^]2}'(c.),.1C=?{"
  ":(i12)^]2}'(c'),.1C=?{${.3,:1^[01},'(y5:quote),l2]2}'(c`),.1C=?{${.3,:"
  "1^[01},'(y10:quasiquote),l2]2}'(cn),.1C=?{'(s54:unsupported number syn"
  "tax (implementation restriction)),.2,@(y10:read-error)[22}'(cd),.1C=?{"
  "'(s17:invalid delimiter),.2,@(y10:read-error)[22}'(cy),.1C=?{'(s25:uns"
  "upported symbol syntax),.2,@(y10:read-error)[22}'(cz),.1C=?{'(s13:inva"
  "lid token),.2,@(y10:read-error)[22}'(c,),.1C=?{.1R1,.0R8?{'(s19:end of"
  " file after ,),.3,@(y10:read-error)[32}'(c@),.1C=?{.2R0${.4,:1^[01},'("
  "y16:unquote-splicing),l2]3}${.4,:1^[01},'(y7:unquote),l2]3}'(c%22),.1C"
  "=?{n,,#0.3,:(i11),.2,&3{%1:2R0,.0R8?{'(s27:end of file within a string"
  "),:2,@(y10:read-error)[22}'(c%5c),.1C=?{${'(y6:string),:2,:1^[02},.0?{"
  ".2,.1c}{.2},:0^[31}'(c%22),.1C=?{.1A9X3]2}.1,.1c,:0^[21}.!0.0^_1[21}'("
  "c|),.1C=?{n,,#0.3,:(i11),.2,&3{%1:2R0,.0R8?{'(s29:end of file within a"
  " |symbol|),:2,@(y10:read-error)[22}'(c%5c),.1C=?{${'(y6:symbol),:2,:1^"
  "[02},.0?{.2,.1c}{.2},:0^[31}'(c|),.1C=?{.1A9X3X5]2}.1,.1c,:0^[21}.!0.0"
  "^_1[21}'(c#),.1C=?{.1R1,.0R8?{'(s19:end of file after #),.3,@(y10:read"
  "-error)[32}'(c!),.1C=?{.2R0${.4,:(i10)^[01},'(l2:y9:fold-case;y12:no-f"
  "old-case;),.1A1?{'(y9:fold-case),.1q:!(i14):(i14)^,.4P79.3,:8^[41}.0Y0"
  "?{.0Y6]4}.0,'(s24:unexpected name after #!),.5,@(y10:read-error)[43}'("
  "ct),.1Ci=,.0?{.0}{'(cf),.2Ci=,.0?{.0}{'(cs),.3Ci=,.0?{.0}{'(cu),.4Ci=,"
  ".0?{.0}{'(cc),.5Ci=}_1}_1}_1}_1?{${.4,:1^[01},${.2,@(y15:symbol-downca"
  "se)[01},'(l2:y1:t;y4:true;),.1A1?{t]5}'(l2:y1:f;y5:false;),.1A1?{f]5}'"
  "(y2:u8),.1v?{'0,${.3,.8,:9^[02}E2]5}'(y2:s8),.1v?{'1,${.3,.8,:9^[02}E2"
  "]5}'(y3:u16),.1v?{'2,${.3,.8,:9^[02}E2]5}'(y3:s16),.1v?{'3,${.3,.8,:9^"
  "[02}E2]5}'(y3:u32),.1v?{'4,${.3,.8,:9^[02}E2]5}'(y3:s32),.1v?{'5,${.3,"
  ".8,:9^[02}E2]5}'(y3:u64),.1v?{'6,${.3,.8,:9^[02}E2]5}'(y3:s64),.1v?{'7"
  ",${.3,.8,:9^[02}E2]5}'(y3:f32),.1v?{'(i10),${.3,.8,:9^[02}E2]5}'(y3:f6"
  "4),.1v?{'(i11),${.3,.8,:9^[02}E2]5}'(y3:c64),.1v?{'(i14),${.3,.8,:9^[0"
  "2}E2]5}'(y4:c128),.1v?{'(i15),${.3,.8,:9^[02}E2]5}.1,'(s23:unexpected "
  "name after #),.6,@(y10:read-error)[53}'(c&),.1C=?{.2R0${.4,:1^[01}b]3}"
  "'(c;),.1C=?{.2R0${.4,:1^[01}.2,:8^[31}'(c|),.1C=?{.2R0${,#0.5,.1,&2{%0"
  ":1R0,.0R8?{'(s25:end of file in #| comment),:1,@(y10:read-error)[12}'("
  "c|),.1C=?{:1R1,.0R8?{'(s25:end of file in #| comment),:1,@(y10:read-er"
  "ror)[22}'(c#),.1C=?{:1R0]2}:0^[20}'(c#),.1C=?{:1R1,.0R8?{'(s25:end of "
  "file in #| comment),:1,@(y10:read-error)[22}'(c|),.1C=?{:1R0${:0^[00}:"
  "0^[20}:0^[20}:0^[10}.!0.0^_1[00}.2,:8^[31}'(c(),.1C=?{.2R0${f,:7^,.6,."
  "5,:6^[04}X1]3}'(c%5c),.1C=?{.2R0.2R1,.0R8?{'(s20:end of file after #%5"
  "c),.4,@(y10:read-error)[42}.0,'(cx)C=?{.3R0${.5R1,:4^[01}?{.0]4}f,.4,:"
  "5^[42}.0C4?{${.5,:1^[01},'1,.1X4S3=?{.1]5}'(y4:null),.1v?{'0X9]5}'(y5:"
  "space),.1v?{'(c )]5}'(y5:alarm),.1v?{'(c%07)]5}'(y9:backspace),.1v?{'("
  "c%08)]5}'(y6:delete),.1v?{'(i127)X9]5}'(y6:escape),.1v?{'(i27)X9]5}'(y"
  "3:tab),.1v?{'(c%09)]5}'(l2:y7:newline;y8:linefeed;),.1A1?{'(c%0a)]5}'("
  "y4:vtab),.1v?{'(c%0b)]5}'(y4:page),.1v?{'(c%0c)]5}'(y6:return),.1v?{'("
  "c%0d)]5}.0,'(s15:unknown #%5c name),.6,@(y10:read-error)[53}.3R0.0]4}."
  "0C5?{:0?{${'(s44:#N=/#N# notation is not allowed in this mode),.5,@(y1"
  "0:read-error)[02}}n,,#0.4,.1,:3,:2,:1,&5{%1:4R0,.0R8?{'(s32:end of fil"
  "e within a #N notation),:4,@(y10:read-error)[22}.0C5?{.1u?{'(c0),.1C=}"
  "{f}?{.1}{.1,.1c},:3^[21}'(c#),.1C=?{${.3,:2^[01},.2u?{'(s1:0)}{.2A9X3}"
  ",.1a,.0?{.0]5}.1,'(s22:unknown #n# reference:),:4,@(y10:read-error)[53"
  "}'(c=),.1C=?{${.3,:2^[01},.2u?{'(s1:0)}{.2A9X3},.1a?{${.2,'(s18:duplic"
  "ate #n= tag:),:4,@(y10:read-error)[03}}fb,${.2,:1^[01},.0,.4sa${:4,:0^"
  "[01},.1,.1q?{.3,'(s24:#n= has itself as target),:4,@(y10:read-error)[7"
  "3}.0,.3sz.0]7}'(s34:invalid terminator for #N notation),:4,@(y10:read-"
  "error)[22}.!0.0^_1[31}.0,'(s16:unknown # syntax),.4,@(y10:read-error)["
  "33}.0,'(s22:illegal character read),.3,@(y10:read-error)[23}.!(i19).(i"
  "19),.(i14),.(i19),.(i17),&4{%4${.3,:3^[01},:2^,.1q?{'(s42:missing car "
  "-- ( immediately followed by .),.3,@(y10:read-error)[52}n,nc,.0,.2,,#0"
  ":3,.7,.2,:0,.(i12),:1,.9,.(i14),:2,&9{%2.0R8?{'(s41:eof inside list --"
  " unbalanced parentheses),:7,@(y10:read-error)[22}:1,.1q?{:2d]2}:0^,.1q"
  "?{:4?{${:7,:3^[01},${:7,:8^[01},:1,.1q?{.1,.4sd:2d]4}.0,'(s31:randomne"
  "ss after form after dot),:7,@(y10:read-error)[43}'(s13:dot in #(...)),"
  ":7,@(y10:read-error)[22}${.2,:5^[01}?{.0d,'(s20:error inside list --),"
  ":7,@(y10:read-error)[23}n,.1c,.0,.3sd.0,${:7,:8^[01},:6^[32}.!0.0^_1[6"
  "2}.!(i20).(i19),.(i12),.(i16),&3{%2'(l6:y3:u32;y3:s32;y3:u64;y3:s64;y3"
  ":c64;y4:c128;),.2A0?{@(y9:opt-tower)~}{f}?{${.3,'(s33:unsupported nume"
  "rical vector type),.4,@(y10:read-error)[03}}'(c(),.1R0q~?{${${.5,'(s23"
  ":invalid ~avector syntax),@(y6:format)[02},.3,@(y10:read-error)[02}}n,"
  "nc,.0,${.4,:2^[01},,#0.5,.5,.2,:2,:0,.8,:1,&7{%2.0R8?{${:6,'(s19:eof i"
  "nside ~avector),@(y6:format)[02},:5,@(y10:read-error)[22}:0^,.1q?{:1d]"
  "2}${.2,:2^[01}?{.0d,${:6,'(s24:error inside ~avector --),@(y6:format)["
  "02},:5,@(y10:read-error)[23}'(y2:u8),:6q?{.0I0?{'(i255),.1,,'0I>!;I>!}"
  "{f}}{f},.0?{.0}{'(y2:s8),:6q?{.1I0?{'(i127),.2,,'(i-128)I>!;I>!}{f}}{f"
  "},.0?{.0}{'(y3:u16),:6q?{.2I0?{'(i65535),.3,,'0I>!;I>!}{f}}{f},.0?{.0}"
  "{'(y3:s16),:6q?{.3I0?{'(i32767),.4,,'(i-32768)I>!;I>!}{f}}{f},.0?{.0}{"
  "'(y3:u32),:6q?{.4Nw?{.4Ti?{'0,.5<!?{'(i32),.5G8I>!}{f}}{f}}{f}}{f},.0?"
  "{.0}{'(y3:s32),:6q?{.5Nw?{.5Ti?{'(i32),.6G8I<}{f}}{f}}{f},.0?{.0}{'(y3"
  ":u64),:6q?{.6Nw?{.6Ti?{'0,.7<!?{'(i64),.7G8I>!}{f}}{f}}{f}}{f},.0?{.0}"
  "{'(y3:s64),:6q?{.7Nw?{.7Ti?{'(i64),.8G8I<}{f}}{f}}{f},.0?{.0}{'(y3:f32"
  "),:6q?{.8J0}{f},.0?{.0}{'(y3:f64),:6q?{.9J0}{f},.0?{.0}{'(y3:c64),:6q?"
  "{.(i10)N0?{.(i10)Tj}{f}}{f},.0?{.0}{'(y4:c128),:6q?{.(i11)N0?{.(i11)Tj"
  "}{f}}{f}}_1}_1}_1}_1}_1}_1}_1}_1}_1}_1}_1?{n,.1c,.0,.3sd.0,${:5,:3^[01"
  "},:4^[32}.0,${:6,:6,'(s29:invalid ~a inside ~avector --),@(y6:format)["
  "03},:5,@(y10:read-error)[23}.!0.0^_1[32}.!(i21).(i23),&1{%2.0R0,.0R8?{"
  "${.4,'(s20:end of file within a),.5,@(y10:read-error)[03}}'(c%5c),.1C="
  ",.0?{.0}{'(c%22),.2C=,.0?{.0}{'(c|),.3C=}_1}_1?{.0]3}'(ca),.1C=?{'(c%0"
  "7)]3}'(cb),.1C=?{'(c%08)]3}'(ct),.1C=?{'(c%09)]3}'(cn),.1C=?{'(c%0a)]3"
  "}'(cv),.1C=?{'(c%0b)]3}'(cf),.1C=?{'(c%0c)]3}'(cr),.1C=?{'(c%0d)]3}'(c"
  "x),.1C=?{t,.2,:0^[32}'(y6:string),.3q?{.0C1}{f}?{.1R1,'(c%0a),.2C=,,#0"
  ".0,.5,&2{%2.1R8,.0?{.0}{.2C1~}_1?{.0?{f]2}'(s32:no newline in line end"
  "ing escape),:0,@(y10:read-error)[22}.0?{'(c%0a),.2C=}{f}?{f]2}:0R0:0R1"
  ",.1?{.1}{'(c%0a),.3C=},:1^[22}.!0.0^_1[32}.0,'(y1::),.4,'(s22:invalid "
  "char escape in),.5,@(y10:read-error)[35}.!(i22).8,.(i17),.(i17),.(i12)"
  ",&4{%2,#0:3,.2,&2{%1.0u?{'(s31:%5cx escape sequence is too short),:0,@"
  "(y10:read-error)[12}'(i16),.1A9X3X7,:1^,.1>?{'(s27:%5cx escape sequenc"
  "e overflow),:0,@(y10:read-error)[22}.0X9]2}.!0'0,n,.3R1,,#0.0,.6,:0,:1"
  ",.8,.(i11),:2,&7{%3.0R8?{:1?{'(s27:end of file within a string),:5,@(y"
  "10:read-error)[32}.1,:2^[31}:1?{'(c;),.1C=}{f}?{:5R0.1,:2^[31}:1~?{${."
  "2,:0^[01}}{f}?{.1,:2^[31}${.2,:3^[01}~?{.0,'(s37:unexpected char in %5"
  "cx escape sequence),:5,@(y10:read-error)[33}:4^,.3>?{'(s30:%5cx escape"
  " sequence is too long),:5,@(y10:read-error)[32}:5R0'0,.3v?{'(c0),.1C=}"
  "{f}?{.2}{'1,.3+},.2,.2c,:5R1,:6^[33}.!0.0^_1[33}.!(i23)${.(i26),.(i22)"
  "^[01},${.2,.(i18)^[01}~?{.2^?{.0,.9^[(i28)1}.0](i28)}.0d,'(s17:unexpec"
  "ted token:),.(i27),@(y10:read-error)[(i28)3",

  "C", 0,
  "&0{%1f,f,.2,@(y5:%25read)[13}%x,&0{%0f,f,Pi,@(y5:%25read)[03}%x,&2{|00"
  "|11%%}@!(y4:read)",

  "C", 0,
  "&0{%1f,t,.2,@(y5:%25read)[13}%x,&0{%0f,t,Pi,@(y5:%25read)[03}%x,&2{|00"
  "|11%%}@!(y11:read-simple)",

  "C", 0,
  "&0{%1t,t,.2,@(y5:%25read)[13}%x,&0{%0t,t,Pi,@(y5:%25read)[03}%x,&2{|00"
  "|11%%}@!(y14:read-simple-ci)",

  "P", "write-substring",
  "%4.3,.3,.3,.3S7W1]4",

  "C", 0,
  "&0{%4.1,.4,.4,.3,@(y15:write-substring)[44}%x,&0{%3.1,.1S3,.4,.3,@(y15"
  ":write-substring)[34}%x,&0{%2.1,.1W1]2}%x,&0{%1Po,.1W1]1}%x,&4{|10|21|"
  "32|43%%}@!(y12:write-string)",

  "P", "write-subbytevector",
  "%4.1,,#0.0,.3,.7,.7,&4{%1:0,.1I<!?{]1}:1,.1,:2B4W2'1,.1I+,:3^[11}.!0.0"
  "^_1[41",

  "C", 0,
  "&0{%4.1,.4,.4,.3,@(y19:write-subbytevector)[44}%x,&0{%3.1,.1B3,.4,.3,@"
  "(y19:write-subbytevector)[34}%x,&0{%2.1,.1W3]2}%x,&0{%1Po,.1W3]1}%x,&4"
  "{|10|21|32|43%%}@!(y16:write-bytevector)",

  "C", 0,
  "Zs@!(y10:*host-sig*)",

  "P", "directory-separator",
  "%0'6,@(y10:*host-sig*)S4]0",

  "P", "path-separator",
  "%0'7,@(y10:*host-sig*)S4]0",

  "C", 0,
  "'8,@(y10:*host-sig*)S4,'(c9),.1v?{'(y8:c99-math)}{f}_1@!(y18:c99-math-"
  "available)",

  "C", 0,
  "'9,@(y10:*host-sig*)S4,'(cx),.1v?{'(y8:xsi-math)}{f}_1@!(y18:xsi-math-"
  "available)",

  "C", 0,
  "'0,@(y10:*host-sig*)S4,'(cw),.1v?{'(y7:windows)}{'(cm),.1v?{'(y6:macos"
  "x)}{'(cl),.1v?{'(y5:linux)}{'(cu),.1v?{'(y4:unix)}{f}}}}_1@!(y13:skint"
  "-host-os)",

  "C", 0,
  "'4,@(y10:*host-sig*)S4,'(cl),.1v?{'(y13:little-endian)}{'(cb),.1v?{'(y"
  "10:big-endian)}{f}}_1@!(y21:skint-host-endianness)",

  "C", 0,
  "'(i11),@(y10:*host-sig*)S4,'(cu),.1v?{'(y12:full-unicode)}{f}_1@!(y11:"
  "opt-unicode)",

  "C", 0,
  "'(i12),@(y10:*host-sig*)S4,'(ce),.1v?{'(y12:enhanced-tty)}{f}_1@!(y10:"
  "opt-enhtty)",

  "C", 0,
  "'(i13),@(y10:*host-sig*)S4,'(ct),.1v?{'(y18:full-numeric-tower)}{f}_1@"
  "!(y9:opt-tower)",

  "C", 0,
  "'(i14),@(y10:*host-sig*)S4,'(cg),.1v?{'(y7:threads)}{f}_1@!(y11:opt-th"
  "reads)",

  "C", 0,
  "${'(i18),'(i16),@(y10:*host-sig*)S7X5,@(y14:make-parameter)[01}@!(y16:"
  "current-language)",

  "C", 0,
  "${'(i20),'(i18),@(y10:*host-sig*)S7X5,@(y14:make-parameter)[01}@!(y15:"
  "current-country)",

  "C", 0,
  "${'1Zf,.0?{.0X5,l1}{n}_1,@(y14:make-parameter)[01}@!(y22:current-local"
  "e-details)",

  "C", 0,
  "'3Zf@!(y20:enhanced-tty-library)",

  "C", 0,
  "&0{%2.1?{.0,@(y17:current-directory)[21}.0]2}%x,&0{%1.0F9,.0?{.0]2}.1,"
  "'(s26:cannot change directory to),@(y5:error)[22}%x,&0{%0F8]0}%x,&3{|0"
  "0|11|22%%}@!(y17:current-directory)",

  "P", "%command-line",
  "%0'0,n,,#0.0,&1{%2.1Z0,.0?{'1,.3I+,.2,.2c,:0^[32}.1A8]3}.!0.0^_1[02",

  "C", 0,
  "${${@(y13:%25command-line)[00},@(y14:make-parameter)[01}@!(y12:command"
  "-line)",

  "C", 0,
  "@(y5:skint),@(y4:r7rs),l2@!(y10:*features*)",

  "C", 0,
  "@(y13:skint-host-os)?{@(y10:*features*),@(y13:skint-host-os)c@!(y10:*f"
  "eatures*)}",

  "C", 0,
  "@(y21:skint-host-endianness)?{@(y10:*features*),@(y21:skint-host-endia"
  "nness)c@!(y10:*features*)}",

  "C", 0,
  "@(y18:c99-math-available)?{@(y10:*features*),@(y18:c99-math-available)"
  "c@!(y10:*features*)}",

  "C", 0,
  "@(y18:xsi-math-available)?{@(y10:*features*),@(y18:xsi-math-available)"
  "c@!(y10:*features*)}",

  "C", 0,
  "@(y9:opt-tower)?{@(y10:*features*),'(y6:ratios)c@!(y10:*features*)}",

  "C", 0,
  "@(y9:opt-tower)?{@(y10:*features*),'(y7:complex)c@!(y10:*features*)}",

  "C", 0,
  "@(y9:opt-tower)?{@(y10:*features*),'(y13:exact-complex)c@!(y10:*featur"
  "es*)}",

  "C", 0,
  "@(y9:opt-tower)?{@(y10:*features*),'(y12:exact-closed)c@!(y10:*feature"
  "s*)}",

  "C", 0,
  "@(y9:opt-tower)?{@(y10:*features*),@(y9:opt-tower)c@!(y10:*features*)}",

  "C", 0,
  "@(y11:opt-unicode)?{@(y10:*features*),@(y11:opt-unicode)c@!(y10:*featu"
  "res*)}",

  "C", 0,
  "@(y10:opt-enhtty)?{@(y10:*features*),@(y10:opt-enhtty)c@!(y10:*feature"
  "s*)}",

  "C", 0,
  "@(y11:opt-threads)?{@(y10:*features*),@(y11:opt-threads)c@!(y10:*featu"
  "res*)}",

  "C", 0,
  "@(y10:*features*)A8@!(y10:*features*)",

  "C", 0,
  "&0{%2.1?{.0,@(y8:features)[21}.0]2}%x,&0{%1.0L0?{.0@!(y10:*features*)]"
  "1}.0,'(s25:cannot change features to),@(y5:error)[12}%x,&0{%0@(y10:*fe"
  "atures*)]0}%x,&3{|00|11|22%%}@!(y8:features)",

  "P", "feature-available?",
  "%1.0Y0?{${@(y8:features)[00},.1A0]1}f]1",

  "C", 0,
  "f,#0.0,&1{%0:0^,.0?{.0]1}'0,n,,#0.0,:0,&2{%2.1Z2,.0?{.0,'(c=)S8,.0?{.0"
  ",'0,.3S7}{.1},.1?{.2S3,'1,.3I+,.4S7}{'(s0:)},'1,.6I+,.5,.2,.4cc,:1^[62"
  "}.1A8:!0:0^]3}.!0.0^_1[12}_1@!(y25:get-environment-variables)",

  "P", "delete-file",
  "%1.0F1,.0?{.0]2}.1,'(s18:cannot delete file),@(y10:file-error)[22",

  "P", "emergency-exit",
  "%!0.0u?{tZ9]1}.0aZ9]1",

  "C", 0,
  "@(y14:emergency-exit)@!(y4:exit)",

  "P", "%make-exit",
  "%1.0,&1{%!0.0u?{t,:0[11}.0a,:0[11}]1",

  "P", "%set-exit!",
  "%1.0@!(y4:exit)]1",

  "C", 0,
  "${k0,${.2,@(y10:%25make-exit)[01}@!(y4:exit)'(y8:continue)_3},'(y8:con"
  "tinue),.1q~?{${.2,@(y14:emergency-exit)[01}}_1",

  "C", 0,
  "${@(y5:write),@(y14:make-parameter)[01}@!(y19:format-pretty-print)",

  "P", "make-inexact-formatter",
  "%1,#0&0{%3.2?{.2,.2,'(i10),.3NjE6!]3}'(i10),.1E8]3}.!0.1,.1,&2{%4,,,,#"
  "0#1#2#3'0,.7<!?{:1}{f}.!0'0,.7<!?{'(i100),.7>!?{.6}{f}}{f}.!1.4N0?{${."
  "3^,.3^,.8,:0^[03}}{.4}.!2.2^S0?{.2^S3}{f}.!3.3^?{.3^,.6>}{f}?{.7,'(c )"
  ",.5^,.8-S2W4}.7,.3^W4]8}]2",

  "C", 0,
  "${${'(cf),@(y22:make-inexact-formatter)[01},@(y14:make-parameter)[01}@"
  "!(y18:format-fixed-print)",

  "C", 0,
  "${${'(ce),@(y22:make-inexact-formatter)[01},@(y14:make-parameter)[01}@"
  "!(y24:format-exponential-print)",

  "C", 0,
  "${${'(cg),@(y22:make-inexact-formatter)[01},@(y14:make-parameter)[01}@"
  "!(y20:format-general-print)",

  "C", 0,
  "${@(y7:newline),@(y14:make-parameter)[01}@!(y17:format-fresh-line)",

  "C", 0,
  "${'(s89:supported directives: ~~ ~%25 ~& ~t ~_ ~a ~s ~w ~y ~c ~b ~o ~d"
  " ~x ~e ~f ~g ~? ~k ~* ~N@* ~!),@(y14:make-parameter)[01}@!(y18:format-"
  "help-string)",

  "P", "fprintf",
  "%!2,,,,,#0#1#2#3#4&0{%1.0p?{.0a]1}'(s35:format: no argument for ~ dire"
  "ctive),@(y5:error)[11}.!0&0{%1.0p?{.0d]1}'(s44:format: not enough argu"
  "ments for ~ directive),@(y5:error)[11}.!1&0{%1.0p?{.0a]1}'(s30:format:"
  " incomplete ~ directive),@(y5:error)[11}.!2&0{%3.1N0?{.2,.1,.3E8W4]3}."
  "2,.2W4]3}.!3.2,&1{%4.1,${.3,:0^[01},.2,,#0.7,.1,:0,.9,&4{%3.1C5?{'0,.3"
  "z<?{'0,.3sz}.1Cv,'(i10),.4z*+,.3sz.2,${.3d,:1^[01},.2d,:2^[33}'(c,),.2"
  "C=?{:0,${.3d,:1^[01},.2d,:2^[33}'(c@),.2C=?{t,:3sz.0d]3}.0]3}.!0.0^_1["
  "43}.!4.5,.8X2,,#0.0,.(i10),.8,.6,.8,.(i13),.(i13),&7{%2.0u?{.1]2}'(c~)"
  ",.1aC=?{.0du?{${'(s34:format: incomplete escape sequence),@(y5:error)["
  "01}}'(i-1),#0'(i-1),#0f,#0${.2,.4,.6,.8d,:0^[04},.0aCd,'(c~),.1v?{:5,'"
  "(c~)W0.6,.2d,:6^[72}'(c%25),.1v?{:5W6.6,.2d,:6^[72}'(ct),.1v?{:5,'(c%0"
  "9)W0.6,.2d,:6^[72}'(c_),.1v?{:5,'(c )W0.6,.2d,:6^[72}'(c&),.1v?{${:5,$"
  "{@(y17:format-fresh-line)[00}[01}.6,.2d,:6^[72}'(c!),.1v?{:5P71.6,.2d,"
  ":6^[72}'(cs),.1v?{:5,${.9,:3^[01}W5${.8,:2^[01},.2d,:6^[72}'(ca),.1v?{"
  ":5,${.9,:3^[01}W4${.8,:2^[01},.2d,:6^[72}'(cw),.1v?{:5,${.9,:3^[01}W7$"
  "{.8,:2^[01},.2d,:6^[72}'(cc),.1v?{:5,${.9,:3^[01}W0${.8,:2^[01},.2d,:6"
  "^[72}'(cb),.1v?{${:5,${.(i11),:3^[01},'2,:4^[03}${.8,:2^[01},.2d,:6^[7"
  "2}'(co),.1v?{${:5,${.(i11),:3^[01},'8,:4^[03}${.8,:2^[01},.2d,:6^[72}'"
  "(cd),.1v?{${:5,${.(i11),:3^[01},'(i10),:4^[03}${.8,:2^[01},.2d,:6^[72}"
  "'(cx),.1v?{${:5,${.(i11),:3^[01},'(i16),:4^[03}${.8,:2^[01},.2d,:6^[72"
  "}'(ch),.1v?{:5,${@(y18:format-help-string)[00}W4.6,.2d,:6^[72}'(cy),.1"
  "v?{${:5,${.(i11),:3^[01},${@(y19:format-pretty-print)[00}[02}${.8,:2^["
  "01},.2d,:6^[72}'(ce),.1v?{${:5,.6^,.8^,${.(i13),:3^[01},${@(y24:format"
  "-exponential-print)[00}[04}${.8,:2^[01},.2d,:6^[72}'(cf),.1v?{${:5,.6^"
  ",.8^,${.(i13),:3^[01},${@(y18:format-fixed-print)[00}[04}${.8,:2^[01},"
  ".2d,:6^[72}'(cg),.1v?{${:5,.6^,.8^,${.(i13),:3^[01},${@(y20:format-gen"
  "eral-print)[00}[04}${.8,:2^[01},.2d,:6^[72}'(l2:c?;ck;),.1A1?{${${${.("
  "i12),:2^[01},:3^[01},${.(i11),:3^[01}X2,:6^[02}${${.(i10),:2^[01},:2^["
  "01},.2d,:6^[72}'(c*),.1v?{.2^?{:1g,.5^,,'0>!;>!}{f}?{.4^,:1A6,.2d,:6^["
  "72}.6g,.5^,,'0>!;>!?{.4^,.7A6,.2d,:6^[72}'(i-1),.5^=?{${.8,:2^[01},.2d"
  ",:6^[72}'(s28:format: invalid ~* directive),@(y5:error)[71}.1a,'(s32:f"
  "ormat: unrecognized ~ directive),@(y5:error)[72}:5,.1aW0.1,.1d,:6^[22}"
  ".!0.0^_1[82",

  "P", "printf",
  "%!1${.2,.4c,Poc,@(y7:fprintf),@(y13:apply-to-list)[02}Y9]2",

  "P", "format",
  "%!1f,.2q,.0?{.0}{.2S0}_1?{P51,.2?{.1,.3c}{.1},${.2,.4c,@(y7:fprintf),@"
  "(y13:apply-to-list)[02}.1P90]4}t,.2q?{${.2,Poc,@(y7:fprintf),@(y13:app"
  "ly-to-list)[02}Y9]2}${.2,.4c,@(y7:fprintf),@(y13:apply-to-list)[02}Y9]"
  "2",

  "P", "write-to-string",
  "%1P51,.0,.2W5.0P90,.1P61.0]3",

  "P", "read-from-string",
  "%1.0P50,${${k0,${.2,.8,&2{%0:1,&1{%!0.0,&1{%0:0,@(y6:values),@(y13:app"
  "ly-to-list)[02},:0[11},:0,&1{%0:0,@(y4:read)[01},@(y16:call-with-value"
  "s)[02},.3,&1{%1${k0,${.5,&1{%0:0,R9]1},:0[01}_3}[10},@(y22:with-except"
  "ion-handler)[02}_3}[00},.1P60.0]3",

  "P", "get-next-command-line-option",
  "%3,,,#0#1#2@(y5:error).!0&0{%2,#0'2,.2S3=?{@(y4:cadr)}{@(y5:caddr)}.!0"
  "${.4,.4,.4,&2{%1:1,${.3,:0^[01}e]1},@(y4:memp)[02},.0?{.0aa,.1adddac]4"
  "}f]4}.!1&0{%2.1?{.0S3,.2,,'(i-1)<;<?{.1,.1S4]2}f]2}f]2}.!2.3u?{.3,f,f,"
  ".8[63}'(s2:--),.4aS=?{.3d,f,f,.8[63}'(s1:-),.4aS=?{.3,f,f,.8[63}'(c-),"
  "${'0,.7a,.7^[02}v~?{.3,f,f,.8[63}'(c-),${'0,.7a,.7^[02}v?{'(c-),${'1,."
  "7a,.7^[02}v}{f}?{.3a,.0,'(c=)S8,,,#0#1.2?{${.4,'0,.7,@(y11:string-copy"
  ")[03}}{.3}.!0${.(i10),.3^,.9^[02}.!1.1^?{.1^a?{.2}{f}}{f}?{.7d,${.5,'1"
  "+,.7,@(y11:string-copy)[02},.3^d,.(i12)[(i10)3}.1^?{.1^a?{.7dp}{f}}{f}"
  "?{.7dd,.8da,.3^d,.(i12)[(i10)3}.1^?{.1^a}{f}?{.0^,'(s23:missing option"
  " argument),.6^[(i10)2}.1^?{.1^a~?{.2~}{f}}{f}?{.7d,f,.3^d,.(i12)[(i10)"
  "3}.1^?{.1^a~?{.2}{f}}{f}?{.3,'(s26:unexpected option argument),.6^[(i1"
  "0)2}.0^,'(s14:unknown option),.6^[(i10)2}.3a,.0S3,,,#0#1${'2,'0,.7,@(y"
  "11:string-copy)[03}.!0${.(i10),.3^,.9^[02}.!1.1^?{.1^a?{'2,.3>}{f}}{f}"
  "?{.7d,${'2,.7,@(y11:string-copy)[02},.3^d,.(i12)[(i10)3}.1^?{.1^a?{'2,"
  ".3=?{.7dp}{f}}{f}}{f}?{.7dd,.8da,.3^d,.(i12)[(i10)3}.1^?{.1^a}{f}?{.0^"
  ",'(s23:missing option argument),.6^[(i10)2}.1^?{.1^a~?{'2,.3>}{f}}{f}?"
  "{.7d,${'2,.7,@(y11:string-copy)[02},'(s1:-),Sa2c,f,.3^d,.(i12)[(i10)3}"
  ".1^?{.1^a~}{f}?{.7d,f,.3^d,.(i12)[(i10)3}.0^,'(s14:unknown option),.6^"
  "[(i10)2",

  "P", "print-command-line-options",
  "%!1,,,,#0#1#2#3.4p?{.4a}{Po}.!0&0{%1.0ddda,.1dda,.2da,,,,#0#1#2.3?{.3S"
  "3}{'0}.!0.4?{.4S3}{'0}.!1.5?{.5S3}{'0}.!2'0,.2^,.2^+=?{${.8,'(s22:inva"
  "lid options record),@(y5:error)[02}}'0,.3^=?{'0}{'1,.3^+},'0,.2^>?{'0,"
  ".3^>}{f}?{'2,.3^,.3^++}{.2^,.2^+}+]7}.!1${.7,.4^,@(y5:%25map1)[02}.!2$"
  "{.4^,'0c,@(y3:max),@(y13:apply-to-list)[02}.!3${.4^,.8,,#0.0,.6,.(i10)"
  ",&3{%2.0u~?{.1a,.1a,:1^,'(s2:  )W4.0dddda,.1ddda,.2dda,.3da,.0?{.1}{f}"
  "?{:1^,.1W4:1^,'(s2:, )W4:1^,.2W4.2?{:1^,'(s1:=)W4:1^,.3W4}}{.0?{:1^,.1"
  "W4.2?{:1^,'(s1: )W4:1^,.3W4}}{.1?{:1^,.2W4.2?{:1^,'(s1:=)W4:1^,.3W4}}{"
  "f}}}:1^,'(c ),.7,:0^-S2W4:1^,'(s4:    )W4:1^,.4W4:1^W6.7d,.7d,:2^[82}]"
  "2}.!0.0^_1[02}'4,.4^,'2++]6",

  0, 0, 0
};
