const fs=require('node:fs');const vm=require('node:vm');const assert=require('node:assert/strict');
const html=fs.readFileSync(__dirname+'/app.html','utf8');
const script=html.match(/<script>([\s\S]*?)<\/script>/)[1];
new vm.Script(script);
const bootstrap=script.split("\ndocument.querySelectorAll('.nav button')")[0];
function load(saved,settings,extra={},progress){
 const storage=new Map();if(saved)storage.set('vocalima-preview-v1',JSON.stringify(saved));if(settings)storage.set('vocalima-widget-settings-v1',JSON.stringify(settings));if(progress)storage.set('vocalima-learning-v1',JSON.stringify(progress));
 const context={...extra,localStorage:{getItem:k=>storage.get(k)??null,setItem:(k,v)=>storage.set(k,v)}};
 return vm.runInNewContext(bootstrap+`
;({state,widgetSettings,ink:widgetInk(),curated,stylePalette,contrast,gardenInfo,gardenCard,progressPage,treePreview,streakWeek,treeGoal,treeStages,treeFamily,treeFamilies,treeDesign,arabicLabel,arabicLabels,selectedLanguage,interfaceText,languageSetting,todayPage,pomegranateTree,streakCount,recordStudyCompletion,streakTitle,quizPage,quizWord,quizComplete,quizSummary,startQuiz,quizChoices,quizRating,showQuizHint,chooseQuizAnswer,finishQuizQuestion,setQuizCount,reviewFor,reconcileLearning,pronounceWord,pronunciationButton,get learning(){return learning},saved:()=>localStorage.getItem(learningKey)})`,context);
}
// Answers the current question so that it earns the given rating.
function answer(app,rating,at){const word=app.quizWord();if(!word)return false;if(rating==='hard')app.showQuizHint();app.chooseQuizAnswer(app.learning.session.choices.find(c=>(c===word.arabic)===(rating!=='forgot')));assert.equal(app.quizRating(),rating);return app.finishQuizQuestion(word.id,at)}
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

const now=Date.parse('2026-12-18T12:00:00Z');
const second={...own,id:'second',english:'other',arabic:'آخر'};
const third={...own,id:'third',english:'third'};
assert.equal(load().learning.quizCount,10);
const q=load({words:[own,second,third],anchor:'2026-12-17'},null,{}, {quizCount:2,reviews:{own:{due:now-600000,intervalDays:1,reviewCount:1},third:{due:now+86400000,intervalDays:1}},session:null});
q.startQuiz(now);
assert.equal(q.learning.session.ids.join(','),'own,second');
assert.equal(new Set(q.learning.session.ids).size,2);
assert.equal(q.quizWord().id,own.id);
const firstChoices=[...q.learning.session.choices];
assert.equal(firstChoices.length,4);assert.equal(new Set(firstChoices).size,4);assert.equal(firstChoices.filter(c=>c===own.arabic).length,1);
assert.ok(!q.quizPage().includes(own.example));for(const c of firstChoices)assert.ok(q.quizPage().includes(c));assert.ok(!q.quizPage().includes('Correct answer'));
assert.equal(q.finishQuizQuestion(own.id,now),false);
q.showQuizHint();assert.ok(q.quizPage().includes(own.example));assert.deepEqual([...q.learning.session.choices],firstChoices);
assert.equal(q.chooseQuizAnswer('not an answer'),false);
assert.equal(q.chooseQuizAnswer(firstChoices.find(c=>c!==own.arabic)),true);assert.equal(q.chooseQuizAnswer(own.arabic),false);
assert.match(q.quizPage(),/Not quite\./);assert.match(q.quizPage(),/Correct answer/);
const reopened=load({words:[own,second,third],anchor:'2026-12-17'},null,{},JSON.parse(q.saved()));assert.equal(reopened.quizRating(),'forgot');
assert.equal(q.finishQuizQuestion(own.id,now),true);
assert.equal(q.learning.reviews.own.due,now+600000);
assert.equal(q.finishQuizQuestion(own.id,now),false);
assert.equal(q.quizWord().id,second.id);
assert.equal(q.learning.session.chosen,null);assert.equal(q.learning.session.hint,false);assert.ok(q.learning.session.choices.includes(second.arabic));
answer(q,'hard',now);
assert.equal(q.quizComplete(),true);assert.equal(q.quizSummary().score,50);
assert.equal(q.quizSummary().forgot,1);assert.equal(q.quizSummary().hard,1);assert.equal(q.quizSummary().easy,0);
assert.match(q.quizPage(),/Quiz complete!/);assert.match(q.quizPage(),/1 of 2 correct/);
const resumed=load({words:[own,second,third],anchor:'2026-12-17'},null,{},JSON.parse(q.saved()));assert.equal(resumed.quizSummary().score,50);assert.equal(resumed.quizComplete(),true);
q.setQuizCount(50);q.startQuiz(now);assert.equal(q.learning.session,null);q.startQuiz(now,true);assert.equal(q.learning.session.ids.length,3);
q.state.words.splice(0);q.reconcileLearning();assert.equal(q.learning.session,null);assert.equal(Object.keys(q.learning.reviews).length,0);assert.match(q.quizPage(),/Your quiz starts with a word/);
const rForgot=q.reviewFor(null,'forgot',now),rHard=q.reviewFor(null,'hard',now),rEasy=q.reviewFor(null,'easy',now);
assert.equal(rForgot.due-now,600000);assert.equal(rHard.intervalDays,1);assert.equal(rEasy.intervalDays,3);
assert.equal(q.reviewFor(rEasy,'easy',now).intervalDays,8);
assert.equal(q.reviewFor(rEasy,'forgot',now).intervalDays,0);
const single=load({words:[own],anchor:'2026-12-17'});single.setQuizCount(50);single.startQuiz(now);assert.equal(single.learning.session.ids.length,1);answer(single,'easy',now);assert.equal(single.quizSummary().score,100);
single.setQuizCount(0);assert.equal(single.learning.quizCount,1);single.setQuizCount(1000);assert.equal(single.learning.quizCount,50);
const adjective={id:'x',english:'serene',arabic:'هادِئ؛ مطمئن',part:'adjective'},synonym={id:'y',english:'quiet',arabic:'هادئ',part:'adjective'};
const kinds=['adjective','verb'].flatMap(part=>[1,2,3].map(i=>({id:part+i,english:part+i,arabic:part+' '+i,part})));
for(let i=0;i<50;i++){
 assert.deepEqual([...q.quizChoices(adjective,[adjective,synonym,...kinds])].sort(),['adjective 1','adjective 2','adjective 3',adjective.arabic].sort());
 const short=q.quizChoices(adjective,[adjective,synonym]);assert.equal(short.length,4);assert.ok(!short.includes(synonym.arabic));
}
const olderQuiz=load({words:[own],anchor:'2026-12-17'},null,{}, {quizCount:1,reviews:{},session:{id:'old',ids:['own'],results:[],hint:false,answer:true}});
assert.match(olderQuiz.quizPage(),/data-quiz-choice="3"/);assert.equal(olderQuiz.quizRating(),null);
console.log('PASS: multiple choice answers, spaced intervals, due priority, bounded unique quizzes, hidden hints, duplicate taps, scoring, persisted results, deletion and count bounds.');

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

const futureOnly=load({words:[own],anchor:'2026-12-17'},null,{}, {quizCount:10,reviews:{own:{due:now+86400000,intervalDays:1}},session:null});
futureOnly.startQuiz(now);assert.equal(futureOnly.learning.session,null);
futureOnly.startQuiz(now,true);assert.equal(futureOnly.learning.session.ids[0],own.id);
futureOnly.startQuiz(now+86400000);assert.equal(futureOnly.learning.session.ids[0],own.id);
console.log('PASS: future words stay out of normal quizzes and return when due or during explicit early practice.');

const localDate=(y,m,d,h=12)=>new Date(y,m-1,d,h).getTime();
const firstDay=localDate(2027,3,13);
let streakRecord=fresh.recordStudyCompletion(null,firstDay);
assert.equal(fresh.streakCount(null,firstDay),0);
assert.equal(fresh.streakCount(streakRecord,firstDay),1);
streakRecord=fresh.recordStudyCompletion(streakRecord,localDate(2027,3,13,23));assert.equal(streakRecord.count,1);
assert.equal(fresh.streakCount(streakRecord,localDate(2027,3,14)),1);
streakRecord=fresh.recordStudyCompletion(streakRecord,localDate(2027,3,14));assert.equal(streakRecord.count,2);
assert.equal(fresh.streakCount(streakRecord,localDate(2027,3,16)),0);
streakRecord=fresh.recordStudyCompletion(streakRecord,localDate(2027,3,16));assert.equal(streakRecord.count,1);
assert.equal(fresh.recordStudyCompletion(streakRecord,localDate(2027,3,15)).lastStudyDate,localDate(2027,3,16));
let fallRecord=fresh.recordStudyCompletion(null,localDate(2027,11,6));fallRecord=fresh.recordStudyCompletion(fallRecord,localDate(2027,11,7));assert.equal(fallRecord.count,2);
assert.match(fresh.streakTitle(0),/streak-flame is-empty/);assert.match(fresh.streakTitle(0),/Streak: 0 days/);
assert.match(fresh.streakTitle(1),/streak-flame is-lit/);assert.match(fresh.streakTitle(1),/Streak: 1 day/);
const streakRun=load({words:[own,second],anchor:'2026-12-17'});streakRun.startQuiz(firstDay);answer(streakRun,'forgot',firstDay);assert.equal(streakRun.streakCount(streakRun.learning.streak,firstDay),0);
answer(streakRun,'forgot',firstDay);assert.equal(streakRun.streakCount(streakRun.learning.streak,firstDay),1);
const resumedStreak=load({words:[own,second],anchor:'2026-12-17'},null,{},JSON.parse(streakRun.saved()));assert.equal(resumedStreak.streakCount(resumedStreak.learning.streak,firstDay),1);
console.log('PASS: streak completion, same-day deduplication, expiry/restart, DST dates, clock rollback, empty/lit flames, persistence and old progress migration.');

const newGarden=load();assert.equal(newGarden.gardenInfo().totalReviews,0);assert.equal(newGarden.gardenInfo().stage,0);
assert.match(newGarden.progressPage(),/Your progress/);assert.ok(!newGarden.todayPage().includes('Your progress'));assert.match(newGarden.todayPage(),/streak-week/);
assert.equal((newGarden.progressPage().match(/data-tree-preview/g)||[]).length,5);assert.match(newGarden.treePreview(6),/Weeping/);assert.equal(newGarden.gardenInfo().totalReviews,0);
const wednesday=new Date(2027,2,17,12).getTime(),ticks=streak=>newGarden.streakWeek(streak,wednesday).map(d=>+d.studied).join('');
assert.equal(ticks({count:3,lastStudyDate:new Date(2027,2,16,12).getTime()}),'0001110');assert.equal(ticks({count:3,lastStudyDate:new Date(2027,2,15,12).getTime()}),'0000000');assert.equal(ticks(null),'0000000');
for(const [i,total] of [0,5,15,30,60,100].entries()){const g=newGarden.gardenInfo({garden:{totalReviews:total}});assert.equal(g.stage,i);assert.ok(g.fraction>=0&&g.fraction<=1);assert.ok(g.next>total)}
assert.match(newGarden.pomegranateTree(4),/garden-fruit/);assert.ok(!newGarden.pomegranateTree(0).includes('garden-fruit'));
const upgradeGarden=load({words:[own],anchor:'2026-12-17'},null,{}, {quizCount:1,reviews:{own:{due:now-1,intervalDays:1,reviewCount:4}},session:null});
assert.equal(upgradeGarden.gardenInfo().totalReviews,4);upgradeGarden.startQuiz(now);answer(upgradeGarden,'easy',now);assert.equal(upgradeGarden.gardenInfo().totalReviews,5);assert.equal(upgradeGarden.gardenInfo().stage,1);
assert.equal(upgradeGarden.finishQuizQuestion(own.id,now),false);assert.equal(upgradeGarden.gardenInfo().totalReviews,5);
upgradeGarden.state.words.splice(0);upgradeGarden.reconcileLearning();assert.equal(upgradeGarden.gardenInfo().totalReviews,5);
const restoredGarden=load({words:[],anchor:'2026-12-17'},null,{},JSON.parse(upgradeGarden.saved()));assert.equal(restoredGarden.gardenInfo().totalReviews,5);
console.log('PASS: simplified Home, zero-state garden, growth milestones, stage artwork, legacy review migration, duplicate protection and permanent persisted growth.');

for(const [total,tree,progress,grown] of [[0,1,0,0],[99,1,99,0],[100,1,100,1],[101,2,1,1],[249,2,149,1],[250,2,150,2],[251,3,1,2],[450,3,200,3],[451,4,1,3]]){const g=fresh.gardenInfo({garden:{totalReviews:total}});assert.equal(g.treeNumber,tree);assert.equal(g.treeReviews,progress);assert.equal(g.completedTrees,grown)}
assert.equal(fresh.treeGoal(1),100);assert.equal(fresh.treeGoal(2),150);assert.equal(fresh.treeGoal(3),200);
assert.equal(fresh.treeStages(1).join(','),'0,5,15,30,60,100');assert.equal(fresh.treeStages(2).join(','),'0,8,23,45,90,150');
assert.ok(fresh.gardenInfo({garden:{totalReviews:2000000000}}).completedTrees>1000);
assert.notEqual(fresh.pomegranateTree(5,1,false),fresh.pomegranateTree(5,2,false));assert.notEqual(fresh.pomegranateTree(5,20,false),fresh.pomegranateTree(5,21,false));
const history=load({words:[],anchor:'2026-12-17'},null,{}, {quizCount:10,reviews:{},garden:{totalReviews:251},session:null});
assert.match(history.progressPage(),/Trees grown: 2/);assert.match(history.progressPage(),/Tree 3/);assert.match(history.progressPage(),/Complete · 150 reviews/);
assert.match(history.gardenCard(),/Tree 3 · Upright · Seedling/);assert.match(history.gardenCard(),/1 \/ 200 reviews/);
const paged=load({words:[],anchor:'2026-12-17'},null,{}, {quizCount:10,reviews:{},garden:{totalReviews:10000000},session:null});assert.equal((paged.progressPage().match(/class="orchard-tile"/g)||[]).length,12);assert.match(paged.progressPage(),/data-orchard-page/);
console.log('PASS: endless tree goals, completion boundaries, old-total migration, procedural variants, orchard collection and bounded pagination.');

assert.equal(Array.from(fresh.treeFamilies).join(','),'Upright,Weeping,Twisted,Wide Canopy,Twin Trunks,Ancient Roots');
for(let i=0;i<6;i++)for(let j=0;j<5;j++){
 const number=i*5+j+1;assert.equal(fresh.treeFamily(number),fresh.treeFamilies[i]);assert.equal(fresh.treeFamily(number+30),fresh.treeFamilies[i]);
 assert.deepEqual(fresh.treeDesign(number),fresh.treeDesign(number));assert.notDeepEqual(fresh.treeDesign(number),fresh.treeDesign(number+30));
 const first=i*5+1,total=first===1?0:25*(first-1)*(first+2)+1;assert.equal(fresh.gardenInfo({garden:{totalReviews:total}}).treeNumber,first);
}
for(let number=1;number<=90;number++){
 const art=fresh.treeDesign(number);for(const c of [...art.trunks,...art.branches,...art.roots])for(const p of [c.a,c.b,c.c,c.d])assert.ok(Number.isFinite(p.x)&&Number.isFinite(p.y)&&p.x>0&&p.x<300&&p.y>=0&&p.y<230,'geometry bounds '+number);
 assert.equal(art.roots.length>0,art.family==='Ancient Roots');assert.equal(!!art.hollow,art.family==='Ancient Roots');
}
assert.equal(fresh.treeDesign(21).trunks.length,2);assert.match(history.progressPage(),/Family unlocks/);assert.match(history.progressPage(),/Ancient Roots/);
console.log('PASS: requested family order, five trees per family, endless harder cycles, stable distinct geometry, unlocks and canvas bounds.');

for(const label of ['Today’s word','Your progress','Progress','Preview tree','Home','My words','Quiz','Settings','Show hint','Correct!','Not quite.','Next word','See results','Correct','With hint','Missed','Widget size','Style colour','Save word','Cancel'])assert.ok(fresh.arabicLabel(label),label+' Arabic translation');
assert.equal(fresh.arabicLabel('Today’s word'),'كلمة اليوم');
assert.equal(fresh.arabicLabel('Tree 26 · Ancient Roots · In bloom'),'الشجرة 26 · عتيقة الجذور · مزهرة');
assert.equal(fresh.arabicLabel('5 / 100 reviews for this tree · Next growth in 10'),'5 / 100 مراجعة لهذه الشجرة · النمو التالي بعد 10 مراجعة');
assert.equal(fresh.arabicLabel('2 of 5 correct'),'2 من 5 صحيحة');
assert.equal(fresh.arabicLabel('resilient'),null);assert.equal(fresh.arabicLabel(fresh.curated.resilient.example),null);
console.log('PASS: Arabic headings, controls, dynamic progress/results, family labels and untouched vocabulary.');

assert.equal(fresh.selectedLanguage(),'en');assert.equal(fresh.interfaceText('Your progress','en'),'Your progress');assert.equal(fresh.interfaceText('Your progress','ar'),'تقدّمك');
const arLanguage=load(null,{size:'large',color:'#167367',language:'ar'});assert.equal(arLanguage.selectedLanguage(),'ar');assert.equal(arLanguage.widgetSettings.size,'large');assert.equal(arLanguage.widgetSettings.color,'#167367');
const oldLanguage=load(null,{size:'large',color:'#167367'});assert.equal(oldLanguage.selectedLanguage(),'en');assert.equal(oldLanguage.widgetSettings.size,'large');
assert.equal(load(null,{size:'medium',color:'#6250c9',language:'unknown'}).selectedLanguage(),'en');
assert.match(arLanguage.languageSetting(),/aria-checked="true"/);assert.match(fresh.languageSetting(),/aria-checked="false"/);assert.match(fresh.languageSetting(),/dir="ltr"/);
assert.equal(fresh.interfaceText(fresh.curated.resilient.example,'ar'),fresh.curated.resilient.example);
console.log('PASS: English/Arabic language selection, legacy settings preservation, switch state and unchanged vocabulary.');
