import assert from 'node:assert/strict';
import {chapters, lessons, workbook, demoAccounts, roleMeta, allQuestions, lessonActivities} from '../src/data.js';

assert.equal(chapters.length, 12, 'باید ۱۲ فصل داشته باشیم');
assert.equal(lessons.length, 24, 'باید ۲۴ درس داشته باشیم');
assert.equal(workbook.length, 18, 'باید ۱۸ کاربرگه داشته باشیم');
assert.equal(Object.keys(lessonActivities).length, 24, 'برای هر ۲۴ درس باید بسته فعالیت وجود داشته باشد');
assert.equal(new Set(lessons.map(x=>x.id)).size, 24, 'شناسه درس تکراری است');
assert.deepEqual(chapters.flatMap(c=>c.lessons).sort((a,b)=>a-b), Array.from({length:24},(_,i)=>i+1), 'فصل‌ها باید همه درس‌ها را دقیقاً یک بار پوشش دهند');
for (const lesson of lessons) {
  assert.ok(lesson.title && lesson.summary.length >= 5, `محتوای درس ${lesson.id} ناقص است`);
  assert.equal(lesson.questions.length, 6, `درس ${lesson.id} باید ۶ سؤال داشته باشد`);
  assert.ok(lesson.terms.length >= 3, `واژه‌های درس ${lesson.id} کم است`);
  assert.ok(lessonActivities[lesson.id]?.questions?.length >= 3, `فعالیت‌های متن درس ${lesson.id} ناقص است`);
  for (const q of lesson.questions) {
    assert.ok(q.id && q.q && q.why, `فیلدهای سؤال در ${q.id} ناقص است`);
    if (q.type === 'mcq') {
      assert.equal(q.options.length, 4, `${q.id}: سؤال چهارگزینه‌ای باید ۴ گزینه داشته باشد`);
      assert.ok(Number.isInteger(q.answer) && q.answer >= 0 && q.answer < q.options.length, `${q.id}: پاسخ صحیح نامعتبر است`);
    } else if (q.type === 'tf') {
      assert.equal(q.options.length, 2, `${q.id}: سؤال درست/نادرست باید ۲ گزینه داشته باشد`);
      assert.ok(q.answer === 0 || q.answer === 1, `${q.id}: پاسخ درست/نادرست نامعتبر است`);
    } else if (q.type === 'short') {
      assert.equal(typeof q.answer, 'string', `${q.id}: پاسخ تشریحی باید متن باشد`);
      assert.ok(q.answer.length > 20, `${q.id}: پاسخ تشریحی خیلی کوتاه است`);
    } else assert.fail(`${q.id}: نوع سؤال ناشناخته`);
  }
}
assert.equal(allQuestions.length, 144, 'تعداد سؤال‌های بانک باید ۱۴۴ باشد');
assert.equal(new Set(allQuestions.map(q=>q.id)).size, allQuestions.length, 'شناسه سؤال تکراری است');
for (let i=0;i<workbook.length;i++) {
  const w=workbook[i];
  assert.equal(w.id, i+1, 'شماره کاربرگه‌ها باید پیوسته باشد');
  assert.ok(w.prompt && w.steps.length >= 3 && w.answer && w.note, `کاربرگه ${w.id} ناقص است`);
}
for (const role of ['student','parent','teacher','vice','admin']) {
  assert.ok(roleMeta[role]?.nav?.includes('dashboard'), `نقش ${role} داشبورد ندارد`);
}
assert.equal(demoAccounts.length, 5, 'باید حساب نمایشی برای پنج نقش وجود داشته باشد');
console.log('✅ اعتبارسنجی موفق: ۱۲ فصل، ۲۴ درس، ۱۴۴ سؤال، ۲۴ بسته فعالیت متنی، ۱۸ کاربرگه و ۵ نقش کاربری.');
