#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "quickjs.h"
#include "quickjs-libc.h"
int main(int argc,char**argv){
  JSRuntime*rt=JS_NewRuntime(); js_std_init_handlers(rt); JSContext*ctx=JS_NewContext(rt);
  js_std_add_helpers(ctx,argc-1,argv+1);
  size_t len; uint8_t*buf=js_load_file(ctx,&len,argv[1]); if(!buf){fprintf(stderr,"cannot read\n");return 2;}
  JSValue r=JS_Eval(ctx,(char*)buf,len,argv[1],JS_EVAL_TYPE_GLOBAL);
  if(JS_IsException(r)){js_std_dump_error(ctx);return 1;}
  js_std_loop(ctx); return 0; }
