const fs=require('node:fs');const vm=require('node:vm');const assert=require('node:assert/strict');
const html=fs.readFileSync(__dirname+'/app.html','utf8');
const script=html.match(/<script>([\s\S]*?)<\/script>/)[1];
new vm.Script(script);
const bootstrap=script.split("\ndocument.querySelectorAll('.nav button')")[0];
function load(saved,settings,extra={}){const storage=new Map();if(saved)storage.set('vocalima-preview-v1',JSON.stringify(saved));if(settings)storage.set('vocalima-widget-settings-v1',JSON.stringify(settings));const context={...extra,localStorage:{getItem:k=>storage.get(k)??null,setItem:(k,v)=>storage.set(k,v)}};return vm.runInNewContext(bootstrap+'\n;({state,widgetSettings,ink:widgetInk(),curated,stylePalette,contrast,quizPage,nextQuiz,quizWord,pronounceWord,pronunciationButton,showHint:()=>{quiz.hint=true},showAnswer:()=>{quiz.answer=true}})',context)}
const fresh=load();assert.equal(fresh.state.words.length,0);assert.equal(fresh.widgetSettings.size,'medium');assert.equal(fresh.widgetSettings.color,'#6250c9');
const seeds=['serene','curious','fleeting','cherish'].map((english,i)=>({id:String(i),english,...fresh.curated[english]}));
const own={id:'own',english:'myword',arabic:'كلمتي',example:'This is my own sentence.'};
const edited={...seeds[0],id:'edited',arabic:'معنى معدل'};
const migrated=load({words:[...seeds,own,edited],anchor:'2026-12-17',sample:true});
assert.equal(migrated.state.words.length,2);assert.equal(migrated.state.words[0].id,'own');assert.equal(migrated.state.words[1].id,'edited');assert.equal(migrated.state.sample,undefined);
const userList=load({words:[seeds[0],own],anchor:'2026-12-17',sample:false});assert.equal(userList.state.words.length,2);
assert.equal(load(null,{size:'large',color:'#ffffff'}).ink,'#000000');assert.equal(load(null,{size:'large',color:'#167367'}).ink,'#ffffff');
assert.equal(load(null,{size:'invalid',color:'broken'}).widgetSettings.color,'#6250c9');
for(const hex of ['#6250c9','#2657aa','#167367','#a43f69','#303344','#f3e9ce','#ffffff','#000000','#808080'])for(const dark of [false,true]){
 const p=fresh.stylePalette(hex,dark);
 assert.ok(fresh.contrast(p.accent,p.soft)>=4.5,hex+' accent contrast');
 assert.ok(fresh.contrast(p.ink,p.colour)>=4.5,hex+' button text contrast');
 assert.equal(p.colour,hex);
}
console.log('PASS: empty first launch, safe demo migration, preserved user edits, default/saved widget settings, readable contrast, and current JavaScript syntax.');

const quizState=load({words:[],anchor:'2026-12-17'});
assert.match(quizState.quizPage(),/Your quiz starts with a word/);
const q=load({words:[own],anchor:'2026-12-17'});
assert.equal(q.quizWord().id,own.id);
assert.ok(!q.quizPage().includes(own.example) && !q.quizPage().includes(own.arabic));
q.showHint();assert.ok(q.quizPage().includes(own.example));assert.ok(!q.quizPage().includes(own.arabic));
q.showAnswer();assert.ok(q.quizPage().includes(own.arabic));
q.nextQuiz();assert.ok(!q.quizPage().includes(own.example) && !q.quizPage().includes(own.arabic));
q.state.words.push({...own,id:'second',english:'other'});q.nextQuiz();assert.equal(q.quizWord().id,'second');
q.state.words.splice(1,1);assert.equal(q.quizWord().id,own.id);
q.state.words.splice(0);assert.match(q.quizPage(),/Your quiz starts with a word/);
console.log('PASS: quiz empty state, hidden meaning/sentence, independent reveals, retry, no immediate repeat, and deleted words.');

const speechCalls=[];
const usVoice={lang:'en-US'};
const speech={cancel:()=>speechCalls.push('cancel'),getVoices:()=>[{lang:'ar-SA'},usVoice],speak:u=>speechCalls.push(u)};
const spoken=load({words:[own],anchor:'2026-12-17'},null,{window:{speechSynthesis:speech,SpeechSynthesisUtterance:class {constructor(text){this.text=text}}}});
spoken.pronounceWord('missing');assert.equal(speechCalls.length,0);
spoken.pronounceWord(own.id);
assert.equal(speechCalls[0],'cancel');assert.equal(speechCalls[1].text,own.english);
assert.equal(speechCalls[1].lang,'en-US');assert.equal(speechCalls[1].voice,usVoice);
assert.ok(!speechCalls[1].text.includes(own.arabic));
spoken.pronounceWord(own.id);assert.equal(speechCalls[2],'cancel');
assert.match(spoken.pronunciationButton(own),/aria-label="Pronounce myword"/);
console.log('PASS: pronunciation uses the saved English word and English voice, cancels queued speech, ignores deleted words, and labels its button.');
