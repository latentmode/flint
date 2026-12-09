"""Summarize the paired rubric labels saved with these records."""
import json
from pathlib import Path
from collections import Counter
ROOT=Path(__file__).resolve().parent

def main():
    reviews=json.loads((ROOT/'grades.json').read_text())
    records={(x['arm'],x['panel'],x['id'],x['thinking']):x for x in reviews}
    assert len(records)==len(reviews)==96
    output={}
    for panel in ('legacy','heldout'):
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
    print(json.dumps(output,ensure_ascii=False,indent=2))
if __name__=='__main__':main()
