function fib(n){return n<2?n:fib(n-1)+fib(n-2)}
function t(name,f){const a=Date.now();const r=f();console.log(name,"=",r,(Date.now()-a)+"ms")}
t("fib(27)",()=>fib(27));
t("loop 5M",()=>{let s=0;for(let i=0;i<5e6;i++)s=(s+i*3)|0;return s});
t("sort 100k",()=>{const a=[];let x=1;for(let i=0;i<1e5;i++){x=(x*1103515245+12345)&0x7fffffff;a.push(x)}a.sort((p,q)=>p-q);return a[500]});
t("string 100k",()=>{let s="";for(let i=0;i<1e5;i++)s+=String.fromCharCode(97+i%26);return s.length+s.split("a").length});
