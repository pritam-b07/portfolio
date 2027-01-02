/* XamPilot cloud adapter. Auth and PostgreSQL RLS via Supabase, with revision-checked writes.
   This module never stores plaintext passwords or exposes secret/service-role credentials. */
(() => {
  'use strict';
  const config = window.MISSION_CONFIG || {};
  const configured = /^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i.test(config.supabaseUrl || '') && typeof config.supabasePublishableKey === 'string' && config.supabasePublishableKey.length > 20 && !config.supabasePublishableKey.startsWith('sb_secret_');
  const enabled = configured && config.requireAuth === true;
  let client, hooks, account = null, revision = 0, pending = null, inflight = null, conflict = false, ready = false, loading = false, generation = 0, recovery = false, mode = 'login', dirty = false;
  let deleting = false, deletedId = null;
  const $ = id => document.getElementById(id);
  const clone = x => JSON.parse(JSON.stringify(x));
  const root = () => location.origin + location.pathname;
  const show = (id, visible) => $(id).hidden = !visible;
  const status = (label, cls='') => { const node=$('syncStatus'); if(node){node.textContent=label;node.className='sync-state '+cls;} };
  function closeAccountMenu(focus=false){const menu=$('accountDropdown'),toggle=$('accountToggle');if(!menu||!toggle)return;menu.hidden=true;toggle.setAttribute('aria-expanded','false');if(focus)toggle.focus();}
  function header(){let ei=$('accountInfo');if(!ei)return;if(!enabled){ei.replaceChildren();return;}if(!$('headerDisplayName')){
    ei.innerHTML='<button type="button" id="accountToggle" class="header-account" aria-label="Account menu" aria-expanded="false" aria-controls="accountDropdown"><span id="headerAvatar" class="header-avatar"></span><span class="header-account-copy"><strong id="headerDisplayName">My account</strong><span id="syncStatus" class="sync-state"></span></span><span class="account-chevron" aria-hidden="true"></span></button><div id="accountDropdown" class="account-dropdown" hidden><button type="button" data-page="profile"><span class="account-menu-icon" aria-hidden="true">⚙</span>Account Settings</button><button type="button" class="account-menu-logout" data-action="cloud-signout"><span class="account-menu-icon" aria-hidden="true">↪</span>Log Out</button></div>';
    const toggle=$('accountToggle'),menu=$('accountDropdown');
    toggle.addEventListener('click',()=>{const open=menu.hidden;menu.hidden=!open;toggle.setAttribute('aria-expanded',String(open));});
    toggle.addEventListener('keydown',e=>{if(e.key==='ArrowDown'){e.preventDefault();menu.hidden=false;toggle.setAttribute('aria-expanded','true');menu.querySelector('button')?.focus();}});
    menu.addEventListener('keydown',e=>{const items=[...menu.querySelectorAll('button')],i=items.indexOf(document.activeElement);if(['ArrowDown','ArrowUp','Home','End'].includes(e.key)){e.preventDefault();let next=e.key==='Home'?0:e.key==='End'?items.length-1:(i+(e.key==='ArrowDown'?1:-1)+items.length)%items.length;items[next]?.focus();}});
    menu.addEventListener('click',e=>{if(e.target.closest('button'))closeAccountMenu(true);});
    ei.onfocusout=e=>{if(e.relatedTarget&&!ei.contains(e.relatedTarget))closeAccountMenu();};
  }
    if(!dirty&&!conflict)status('Cloud synced');else if(conflict)status('Conflict · export backup','error');else if(!$('syncStatus').textContent)status('Sync pending','warn');
    $('storageMode').textContent='Private cloud workspace';$('storageHint').textContent='Saved to your Supabase account.';hooks.identityHeader?.();}
  document.addEventListener('click',e=>{if(!$('accountInfo')?.contains(e.target))closeAccountMenu();});
  document.addEventListener('keydown',e=>{if(e.key==='Escape'&&$('accountDropdown')&&!$('accountDropdown').hidden){e.preventDefault();closeAccountMenu(true);}});

  function message(text, bad=false){let node=$('authMessage');if(node){node.textContent=text;node.className='auth-message'+(bad?' error':'');node.hidden=false;}}
  const loginShell = (title, desc, content, links='') => `<div class="auth-brand"><div class="auth-logo"><span class="mark" aria-hidden="true"></span><span class="auth-wordmark">Xam<b>Pilot</b></span></div><h1>Your preparation, organised.</h1><p>A professional workspace for RRB and SSC CGL, with study analytics and secure personal accounts.</p><ul><li>Track common and exam-specific preparation</li><li>Measure performance automatically</li><li>Access your records across devices</li></ul></div><div class="auth-panel"><section class="auth-box"><h2>${title}</h2><p>${desc}</p><div id="authMessage" class="auth-message" role="status" hidden></div>${content}<div class="auth-links">${links}</div></section></div>`;
  function authScreen(next='login', detail=''){
    const deletionDialog=$('deleteProfileDialog');if(deletionDialog)deletionDialog.remove();
    ready=false; mode=next; if($('dialog')?.open)$('dialog').close(); $('fields').replaceChildren(); $('content').replaceChildren(); $('accountInfo').replaceChildren(); show('appShell',false);show('authScreen',true);let title,desc,content,links;
    if(next==='setup'){title='Cloud setup required';desc='The database connection is not ready.';content='<button class="btn primary" id="authRetry">Retry connection</button>';links='';}
    else if(next==='loading'){title='Loading your workspace';desc='Checking your account and private records…';content='';links='';}
    else if(next==='recovery'){title='Set a new password';desc='Choose a new password for your account.';content='<form id="authForm"><label class="field">New password<input name="password" type="password" minlength="8" autocomplete="new-password" required></label><button class="btn primary" type="submit">Update password</button></form>';links='';}
    else{let signup=next==='signup',reset=next==='reset';title=signup?'Create an account':reset?'Reset your password':'Sign in';desc=signup?'Use your email as your user ID.':reset?'We will send a password reset link to your email.':'Continue to your personal preparation dashboard.';content=`<form id="authForm"><label class="field">Email address / user ID<input name="email" type="email" autocomplete="username" required></label>${reset?'':`<label class="field">Password<input name="password" type="password" minlength="8" autocomplete="${signup?'new-password':'current-password'}" required></label>`}<button class="btn primary" type="submit">${signup?'Create account':reset?'Send reset link':'Sign in'}</button></form>`;links=signup||reset?'<button data-auth-mode="login">Back to sign in</button>':'<button data-auth-mode="signup">Create account</button><button data-auth-mode="reset">Forgot password?</button>';}
    $('authScreen').innerHTML=loginShell(title,desc,content,links);if(detail)message(detail,next==='setup');$('authScreen').querySelectorAll('[data-auth-mode]').forEach(b=>b.onclick=()=>authScreen(b.dataset.authMode));if($('authRetry'))$('authRetry').onclick=()=>location.reload();if($('authForm'))$('authForm').onsubmit=submitAuth;
  }
  async function submitAuth(e){e.preventDefault();if(!client)return;const form=e.currentTarget,formData=new FormData(form),button=form.querySelector('button[type=submit]'),action=mode;button.disabled=true;const email=String(formData.get('email')||'').trim(),password=String(formData.get('password')||'');try{let result;if(action==='signup'){result=await client.auth.signUp({email,password,options:{emailRedirectTo:root()}});if(result.error)throw result.error;form.reset();if(!result.data.session)authScreen('login','Check your email for a confirmation link, then sign in.');}else if(action==='reset'){result=await client.auth.resetPasswordForEmail(email,{redirectTo:root()});if(result.error)throw result.error;authScreen('login','If an account exists, a reset link has been requested. Check your email.');}else if(action==='recovery'){result=await client.auth.updateUser({password});if(result.error)throw result.error;recovery=false;await load(result.data.user);hooks.toast('Password updated');}else{result=await client.auth.signInWithPassword({email,password});if(result.error)throw result.error;form.reset();if(result.data.user)await load(result.data.user);}}catch(err){message(err.message||'Authentication failed. Please try again.',true);}finally{if(button.isConnected)button.disabled=false;}}
  async function load(user){if(!user?.id||recovery||user.id===deletedId)return;if(loading&&account?.id===user.id)return;if(ready&&account?.id===user.id){account=user;header();return;}const ticket=++generation;loading=true;ready=false;pending=null;dirty=false;conflict=false;account=user;hooks.setState(hooks.blank());authScreen('loading');try{let q=await client.from('mission_workspaces').select('payload,revision').eq('user_id',user.id).maybeSingle();if(q.error)throw q.error;let data=q.data;if(!data){let ins=await client.from('mission_workspaces').insert({user_id:user.id,payload:hooks.blank(),revision:0});if(ins.error&&ins.error.code!=='23505')throw ins.error;q=await client.from('mission_workspaces').select('payload,revision').eq('user_id',user.id).single();if(q.error)throw q.error;data=q.data;}if(ticket!==generation)return;hooks.setState(hooks.validate(data.payload));revision=Number(data.revision);ready=true;show('authScreen',false);show('appShell',true);if(location.hash && !/^#[a-z]+$/.test(location.hash))history.replaceState({},'',root());header();hooks.render();void examPatterns().then(rows=>{if(ticket===generation)hooks.setExamPatterns?.(rows);}).catch(()=>{});}catch(err){if(ticket===generation){authScreen('setup','Could not load workspace: '+(err.message||'Database error')+'. Check configuration or try again.');}}finally{if(ticket===generation)loading=false;}}
  function clearAccount(){generation++;recovery=false;account=null;ready=false;loading=false;pending=null;conflict=false;dirty=false;revision=0;hooks.setState(hooks.blank());authScreen('login');}
  async function drain(){if(inflight)return inflight;if(!ready||!pending||conflict||!account)return;const ticket=generation,owner=account.id;inflight=(async()=>{while(pending&&ready&&!conflict&&ticket===generation){const snapshot=pending;pending=null;status('Saving…','warn');try{const result=await client.from('mission_workspaces').update({payload:snapshot,revision:revision+1}).eq('user_id',owner).eq('revision',revision).select('revision').maybeSingle();if(ticket!==generation)return;if(result.error)throw result.error;if(!result.data){conflict=true;pending=pending||snapshot;status('Conflict · export backup','error');hooks.toast('Another device saved first. Export your unsaved workspace, then reload the cloud version.');return;}revision=Number(result.data.revision);dirty=!!pending;status(dirty?'Saving…':'Cloud synced',dirty?'warn':'');}catch(err){if(ticket!==generation)return;pending=pending||snapshot;dirty=true;status('Sync failed · retry','error');hooks.toast('Cloud save failed. Your changes are still in this tab; retry or export a backup.');return;}}})().finally(()=>{inflight=null;});return inflight;}
  function save(value){if(!enabled||deleting)return false;if(!ready||!account){hooks.toast('Sign in before saving');return false;}pending=clone(value);dirty=true;status(conflict?'Conflict · export backup':'Saving…',conflict?'error':'warn');if(!conflict)void drain();return true;}
  async function retry(){if(conflict){hooks.toast('Conflict: export your workspace, then reload from cloud.');return;}await drain();if(!dirty)hooks.toast('Cloud data is up to date');}
  async function reload(){if(deleting)return;if(dirty&&!confirm('Discard unsynced in-memory changes and reload the cloud version? Export a backup first.'))return;await inflight;ready=false;pending=null;dirty=false;conflict=false;if(account)await load(account);}
  async function signOut(){if(deleting)return;await drain();if(dirty){hooks.toast('Unsaved changes remain. Export a backup and reload or retry before signing out.');return;}const result=await client.auth.signOut({scope:'local'});if(result.error){hooks.toast('Sign out encountered an error. Please retry.');return;}clearAccount();}
  function accountInfo(){return {enabled,ready,email:account?.email||'',userId:account?.id||null,generation,dirty,conflict};}
  async function start(adapter){hooks=adapter;if(!enabled){if(config.requireAuth)authScreen('setup','Set the Supabase project URL and publishable key. No private records are exposed.');else {show('authScreen',false);show('appShell',true);hooks.render();}return;}authScreen('loading');try{if(!window.supabase?.createClient){await new Promise((resolve,reject)=>{let script=document.createElement('script');script.src='vendor/supabase.js';script.async=true;script.onload=resolve;script.onerror=()=>reject(new Error('Unable to load Supabase SDK'));document.head.appendChild(script);});}client=window.supabase.createClient(config.supabaseUrl,config.supabasePublishableKey,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});client.auth.onAuthStateChange((event,session)=>{setTimeout(()=>{if(deleting&&deletedId&&event==='SIGNED_OUT'&&account?.id===deletedId)return;if(deletedId&&session?.user?.id===deletedId)return;if(event==='SIGNED_OUT'&&deletedId&&!account)return;if(event==='PASSWORD_RECOVERY'){recovery=true;account=session?.user||null;authScreen('recovery');}else if(event==='SIGNED_OUT'){clearAccount();}else if((event==='SIGNED_IN'||event==='INITIAL_SESSION')&&session?.user&&!recovery){void load(session.user);}else if(event==='INITIAL_SESSION'&&!session&&!recovery){authScreen('login');}},0);});const res=await client.auth.getSession();if(res.error)throw res.error;if(!res.data.session&&!recovery)authScreen('login');else if(res.data.session&&!recovery&&!location.hash.includes('type=recovery'))await load(res.data.session.user);}catch(err){authScreen('setup',err.message||'Could not initialise Supabase');}window.addEventListener('beforeunload',e=>{if(dirty){e.preventDefault();e.returnValue='';}});}
  async function compare(days,exam){if(!ready||!account)throw Error('Sign in to view comparisons.');const ticket=generation;await drain();if(ticket!==generation||!ready)throw Error('Account changed; reload comparisons.');if(dirty||conflict)throw Error('Sync your workspace first before viewing comparisons.');const r=await client.rpc('xampilot_compare',{p_days:days,p_exam:exam});if(r.error){if(r.error.code==='PGRST202'||r.error.code==='42883')throw Error('Community comparison is awaiting the administrator’s Supabase database update.');throw Error(r.error.message||'Unable to load comparisons.');}if(ticket!==generation)throw Error('Account changed.');return r.data;}

  function openDeleteProfile(){
    if(!ready||!account||deleting)return;
    if($('deleteProfileDialog'))return;
    const owner=account.id, email=account.email, ticket=generation;
    const dialog=document.createElement('dialog');
    dialog.id='deleteProfileDialog';dialog.setAttribute('aria-labelledby','deleteProfileTitle');
    dialog.innerHTML=`<form id="deleteProfileForm">
      <div class="dialog-head"><div><h2 id="deleteProfileTitle">Permanently delete profile?</h2></div></div>
      <p>This will delete your login, profile, study sessions, mock results, applications and all other saved workspace data. You will be signed out. This action cannot be undone.</p>
      <p><button type="button" class="btn small" data-action="export">Export backup first</button></p>
      <label class="field">Current password<input name="password" type="password" autocomplete="current-password" required></label>
      <label class="field">Type DELETE to confirm<input name="confirmation" autocomplete="off" spellcheck="false" pattern="DELETE" required></label>
      <p id="deleteProfileError" class="delete-profile-error" role="alert"></p>
      <div class="form-actions"><button type="button" class="btn" id="cancelDeleteProfile">Cancel</button><button type="submit" class="btn danger" id="confirmDeleteProfile" disabled>Delete permanently</button></div>
    </form>`;
    document.body.appendChild(dialog);
    const form=dialog.querySelector('form'), password=form.elements.password, confirmation=form.elements.confirmation, submit=$('confirmDeleteProfile'),cancel=$('cancelDeleteProfile'),error=$('deleteProfileError');
    const refresh=()=>{submit.disabled=deleting||!password.value||confirmation.value!=='DELETE';};
    form.addEventListener('input',refresh);
    cancel.onclick=()=>{if(!deleting)dialog.close();};
    dialog.addEventListener('cancel',e=>{if(deleting)e.preventDefault();});
    dialog.addEventListener('close',()=>{password.value='';dialog.remove();});
    form.addEventListener('submit',async e=>{
      e.preventDefault();
      if(deleting||confirmation.value!=='DELETE'||!password.value)return;
      if(!ready||account?.id!==owner||generation!==ticket){error.textContent='Account changed. Close this dialog and try again.';return;}
      deleting=true;submit.disabled=true;cancel.disabled=true;confirmation.disabled=true;password.disabled=true;
      error.textContent='';submit.textContent='Verifying…';
      try{
        // Check the password with Supabase Auth. Never send it to any application database RPC.
        let secret=password.value;password.value='';
        const verified=await client.auth.signInWithPassword({email,password:secret});secret='';
        if(verified.error)throw Error('Password verification failed. Please check your password and try again.');
        if(verified.data.user?.id!==owner||account?.id!==owner||generation!==ticket||!ready)throw Error('Account changed. No account was deleted.');
        await inflight;
        if(account?.id!==owner||generation!==ticket||!ready)throw Error('Account changed. No account was deleted.');
        submit.textContent='Deleting…';
        const result=await client.rpc('xampilot_delete_own_account',{p_expected_user_id:owner,p_confirmation:'DELETE'});
        if(result.error){
          if(['PGRST202','42883'].includes(result.error.code))throw Error('Account deletion is awaiting the administrator’s Supabase database update. No data was deleted.');
          throw Error(result.error.message||'Unable to complete account deletion.');
        }
        if(result.data!==true)throw Error('Deletion could not be confirmed. Please contact the administrator before retrying.');
        deletedId=owner;
        if(account?.id!==owner||generation!==ticket){if(dialog.isConnected)dialog.close();return;}
        pending=null;dirty=false;conflict=false;dialog.close();
        try{const r=await client.auth.signOut({scope:'local'});if(r.error)throw r.error;}catch{
          // Only remove this app's Supabase session key, not any backup or unrelated data.
          try{const ref=new URL(config.supabaseUrl).hostname.split('.')[0];localStorage.removeItem('sb-'+ref+'-auth-token');}catch{}
        }
        clearAccount();
        authScreen('login','Your XamPilot account has been deleted.');
      }catch(err){
        if(dialog.isConnected)error.textContent=err.message||'Deletion could not be confirmed. Please check your connection before retrying.';
      }finally{
        deleting=false;
        if(dialog.isConnected){password.disabled=false;confirmation.disabled=false;cancel.disabled=false;submit.textContent='Delete permanently';refresh();password.focus();}
      }
    });
    dialog.showModal();password.focus();
  }
  async function examPatterns(){if(!ready||!account)throw Error('Sign in first.');const ticket=generation;const r=await client.from('exam_patterns').select('*').order('sort_order',{ascending:true});if(r.error)throw r.error;if(ticket!==generation||!ready)throw Error('Account changed.');return r.data;}
  async function generateRoutine(snapshot){
    if(!ready||!account)throw Error('Sign in first.');
    const ticket=generation,owner=account.id;
    const {data,error}=await client.auth.getSession();
    if(error||!data.session?.access_token||data.session.user.id!==owner||ticket!==generation||!ready)throw Error('Session changed. Sign in again.');
    const res=await fetch('/api/ai-routine',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+data.session.access_token},body:JSON.stringify(snapshot)});
    if(ticket!==generation||!ready)throw Error('Account changed.');
    let result;try{result=await res.json();}catch{throw Error('The AI service is not deployed or is temporarily unavailable.');}
    if(!res.ok)throw Error(result.error||'AI generation failed.');
    return result;
  }
  function resourceSession(){if(!ready||!account)throw Error('Sign in first.');const ticket=generation,id=account.id;return {id,check(){if(!ready||ticket!==generation||account?.id!==id)throw Error('Account changed. Sign in again.');}};}
  function resourceError(err){if(['PGRST202','42P01','42883','PGRST205'].includes(err?.code))return Error('The shared resource database is awaiting administrator setup.');return err||Error('Resource request failed.');}
  async function listResources(query){const session=resourceSession();const [rows,role]=await Promise.all([client.rpc('xampilot_list_resources',query),client.rpc('xampilot_is_resource_admin')]);session.check();if(rows.error)throw resourceError(rows.error);if(role.error)throw resourceError(role.error);return {rows:rows.data,admin:role.data===true};}
  async function setResourceProgress(id,progress){const session=resourceSession();const r=await client.from('xampilot_resource_progress').upsert({user_id:session.id,resource_id:id,bookmarked:progress.bookmarked===true,reading_status:progress.reading_status},{onConflict:'user_id,resource_id'});session.check();if(r.error)throw resourceError(r.error);}
  async function saveResource(id,payload){const session=resourceSession();const role=await client.rpc('xampilot_is_resource_admin');session.check();if(role.error||role.data!==true)throw Error('Only resource administrators can publish or edit shared resources.');const q=client.from('xampilot_resources');const r=await (id?q.update(payload).eq('id',id):q.insert(payload)).select('id').single();session.check();if(r.error)throw resourceError(r.error);}
  window.MissionCloud={enabled,configured,start,save,retry,reload,signOut,accountInfo,header,compare,openDeleteProfile,examPatterns,generateRoutine,listResources,setResourceProgress,saveResource};
})();
