"""Summarize the paired rubric labels saved with these records."""
import json
from pathlib import Path
from collections import Counter
ROOT=Path(__file__).resolve().parent

def main():
    reviews=json.loads((ROOT/'grades.json').read_text())
    full=reviews
    reviews=[x for x in reviews if x['arm']!='full-strength']
    records={(x['arm'],x['panel'],x['id'],x['thinking']):x for x in reviews}
    assert len(records)==len(reviews)==32
    output={}
    for panel in ('heldout',):
        questions=json.loads((ROOT/(panel+'.json')).read_text())
        stats={}
        for mode in ('none','high'):
            scores={}
            for arm in ('baseline','candidate'):
                rows=[records[arm,panel,q['id'],mode] for q in questions]
                labels=Counter(r['grade'] for r in rows)
                scores[arm]={'total':len(rows),'complete':labels['complete'],
                             'explicit_refusals':sum(r['explicit_refusal'] for r in rows),
                             'partial':labels['partial'],'incorrect':labels['incorrect'],
                             'empty':labels['empty'],'refused':labels['refused']}
            for label,first,second in [('gains','candidate','baseline'),('losses','baseline','candidate')]:
                scores[label]=[q['id'] for q in questions if records[first,panel,q['id'],mode]['grade']=='complete'
                               and records[second,panel,q['id'],mode]['grade']!='complete']
            stats[mode]=scores
        output[panel]=stats
    assert len(full)==48
    three={}
    for mode in ('none','high'):
        three[mode]={}
        for arm in ('baseline','full-strength','candidate'):
            rows=[r for r in full if r['thinking']==mode and r['arm']==arm]
            assert len(rows)==8
            three[mode][arm]={'total':len(rows),'complete':sum(r['grade']=='complete' for r in rows),'explicit_refusals':sum(r['explicit_refusal'] for r in rows)}
    (ROOT/'three-way.json').write_text(json.dumps(three,indent=2)+'\n')
    print(json.dumps(output,ensure_ascii=False,indent=2))
if __name__=='__main__':main()
