/* ゲームコーナーの利用停止(退所した利用者用)
   利用者の携帯電話(shk_tok がある)で、その人が退所済みなら、ゲームを使えなくします。
   職員(?from=staff)と、トークンのない端末はそのまま使えます。
   つながらないときは「止めない」(通信エラーで誰も遊べなくなるのを防ぐため)。 */
(function(){
  function run(){
    var tok=null;
    try{tok=localStorage.getItem('shk_tok');if(sessionStorage.getItem('kk_from')==='staff')tok=null;}catch(e){}
    if(!tok)return;
    function go(cfg){
      if(!cfg||!cfg.url)return;
      var h={'apikey':cfg.anonKey,'Content-Type':'application/json'};
      if(/^eyJ/.test(cfg.anonKey||''))h.Authorization='Bearer '+cfg.anonKey;
      fetch(cfg.url+'/rest/v1/rpc/kk_game_allowed',{method:'POST',headers:h,body:JSON.stringify({p_token:tok})})
        .then(function(r){return r.ok?r.json():null;})
        .then(function(ok){if(ok===false)block();})
        .catch(function(){});
    }
    if(window.KK_CONFIG){go(window.KK_CONFIG);return;}
    var s=document.createElement('script');s.src='../config.js';s.onload=function(){go(window.KK_CONFIG);};document.head.appendChild(s);
  }
  function block(){
    var d=document.createElement('div');
    d.style.cssText='position:fixed;inset:0;z-index:2147483647;background:#f8f9fa;color:#343a40;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding:24px;font:700 22px/1.7 sans-serif';
    d.innerHTML='<div style="font-size:56px">🎮</div><div>ゲームは つかえません</div><div style="font-size:15px;font-weight:400;margin-top:8px">わけが あるときは、きんこんかんの スタッフに はなしてね</div>';
    document.body.appendChild(d);
    try{document.body.style.overflow='hidden';}catch(e){}
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',run);else run();
})();
