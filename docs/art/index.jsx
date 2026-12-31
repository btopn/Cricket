import React from 'react';
import {AbsoluteFill, Img, Still, registerRoot, staticFile} from 'remotion';

const font = '"Helvetica Neue", Helvetica, Arial, sans-serif';
const place = (left,top,width) => ({position:'absolute',left,top,width});
const windowStyle = {boxShadow:'0 46px 80px -25px #0009, 0 9px 24px #0002', borderRadius:49,outline:'1.5px solid #ffffff47'};
const shot = (name) => staticFile(name+'.png');

function Silk({light=false}) {
  return <svg style={{position:'absolute',inset:0}} width="1600" height="640" viewBox="0 0 1600 640" fill="none">
    {Array.from({length:88},(_,i)=>{
      const f=i/87;
      const d=light
        ? `M -20 ${340+i*3} C 560 ${700-i*5} 760 ${100+i*7} 1640 ${150-i*3}`
        : `M -40 ${560+i*1.6} C 520 ${635-i*2.6} 580 ${360+i*5} 930 ${275+i*2.4} S 1360 ${78+i*5} 1660 ${-80+i*4}`;
      return <path key={i} d={d} stroke={light?'#fff':'#d5dcea'} strokeWidth={i%12===0?1.7:1.1} opacity={(light?.63:.46)*Math.sin(Math.PI*f)**1.5}/>;
    })}
  </svg>
}
function Hero(){
  return <AbsoluteFill style={{fontFamily:font,background:'radial-gradient(ellipse at 84% 36%,#535860,#191c21 43%,#08090b 80%)',color:'white'}}>
    <Silk/>
    <div style={{...place(92,113,650),display:'flex',alignItems:'center',gap:24}}>
      <Img src={shot('icon')} style={{width:156,marginLeft:-12}}/>
      <div style={{fontSize:125,fontWeight:650,letterSpacing:-7}}>Cricket</div>
    </div>
    <div style={{...place(101,294,680),fontSize:56,letterSpacing:-2.1,lineHeight:1.14,fontWeight:500}}>Dictation that stays<br/>on your Mac.</div>
    <div style={{...place(104,474,600),fontSize:31,letterSpacing:0.15,color:'#c0c3ca'}}>Powered by Telegram’s TinyASR</div>
    <Img src={shot('home')} style={{...place(782,102,728),...windowStyle}}/>
  </AbsoluteFill>
}
function Flow(){
  return <AbsoluteFill style={{fontFamily:font,background:'linear-gradient(120deg,#e7ebef 0%,#a9afb8 54%,#eff2f6 99%)',color:'#141519'}}>
    <Silk light/>
    <Img src={shot('preview')} style={{...place(80,78,726),...windowStyle}}/>
    <div style={{...place(906,117,646),fontSize:63,letterSpacing:-3,lineHeight:1.09,fontWeight:600}}>Start speaking.<br/>Click when ready.</div>
    <div style={{...place(909,302,590),fontSize:34,lineHeight:1.3,letterSpacing:-0.75,color:'#31363c'}}>Your draft catches up in the text field, then follows along as you speak.</div>
    <div style={{...place(909,492,220),background:'#121316',borderRadius:80,boxShadow:'0 12px 22px #0003'}}>
      <Img src={shot('pill')} style={{display:'block',width:220}}/>
    </div>
  </AbsoluteFill>
}

const graphite = 'radial-gradient(ellipse at 32% -40%, #48505c, #191b21 54%, #090a0e)';
const type = {fontFamily:font, letterSpacing:-1, color:'white'};
const keycap = {
  height:114, padding:'0 32px',display:'grid',placeItems:'center',borderRadius:26,
  fontSize:43,background:'linear-gradient(#494c53,#202228)',border:'2px solid #70737b',
  boxShadow:'inset 0 2px 1px #ffffff40, 0 8px 0 #121418,0 18px 28px #0008',
};

function Shortcut(){
  const steps = [
    ['Press to start', <div style={{display:'flex',gap:16}}>
      <span style={{...keycap,fontSize:60}}>⌥</span><span style={keycap}>Space</span>
    </div>],
    ['Say “Meet at eight.”', <div style={{borderRadius:90,background:'#0c0d10',boxShadow:'0 20px 45px #0007'}}>
      <Img src={shot('pill')} style={{display:'block',width:328}}/>
    </div>],
    ['Press again to paste', <div style={{display:'flex',alignItems:'center',fontSize:46,letterSpacing:-1.8}}>
      Meet at eight.<span style={{width:4,height:61,background:'#ffda26',marginLeft:6}}/>
    </div>],
  ];
  return <AbsoluteFill style={{...type,background:graphite,display:'flex',flexDirection:'row',padding:'0 35px'}}>
    {steps.map(([label,visual],i)=><div key={label} style={{position:'relative',flex:1,textAlign:'center'}}>
      <div style={{height:246,paddingTop:28,display:'grid',placeItems:'center'}}>{visual}</div>
      <div style={{fontSize:36,fontWeight:500}}>{label}</div>
      {i<2 && <div style={{...place(490,99,40),fontSize:58,color:'#8b909a'}}>→</div>}
    </div>)}
  </AbsoluteFill>
}

function Settings(){
  return <AbsoluteFill style={{...type,background:'linear-gradient(115deg,#edf0f4,#9099a6 49%,#424853 72%,#111216)'}}>
    <Silk light/>
    {['models','commands'].map((name,i)=><div key={name} style={{...place(74+i*762,56,690)}}>
      <div style={{fontSize:46,letterSpacing:-2,fontWeight:600,color:i?'white':'#14161b',marginBottom:35}}>
        {i?'Turn a phrase into a reply':'Choose a language pack'}
      </div>
      <Img src={shot(name)} style={{...windowStyle,width:'100%',borderRadius:22,display:'block'}}/>
    </div>)}
  </AbsoluteFill>
}

function Memory(){
  return <AbsoluteFill style={{...type,background:graphite,padding:'56px 84px'}}>
    <div style={{fontSize:56,fontWeight:600,letterSpacing:-2.4}}>Memory at fresh idle</div>
    <div style={{color:'#c4c8cf',fontSize:31,marginTop:12,marginBottom:34}}>
      M4 Pro · Median physical footprint of each main process over 60 seconds
    </div>
    {[['Cricket','0.1.0',26],['Superwhisper','3.9.1',33.1]].map(([name,version,mb],i)=>
      <div key={name} style={{display:'flex',alignItems:'center',height:92,fontSize:36}}>
        <div style={{width:365,fontWeight:500}}>{name} <span style={{fontSize:27,color:'#b9bdc5'}}>{version}</span></div>
        <div style={{width:820}}>
          <div style={{height:42,width:mb*24,borderRadius:10,background:i?'linear-gradient(90deg,#626875,#9fa6b2)':'linear-gradient(90deg,#b9c0cb,#fff)',boxShadow:'inset 0 2px 2px #fff4'}}/>
        </div>
        <div style={{marginLeft:'auto',fontSize:44,fontWeight:500}}>{mb.toFixed(1)} MB</div>
      </div>)}
  </AbsoluteFill>
}

function Root(){
  return <>
    <Still id="Hero" width={1600} height={640} component={Hero}/>
    <Still id="Shortcut" width={1600} height={364} component={Shortcut}/>
    <Still id="Flow" width={1600} height={640} component={Flow}/>
    <Still id="Settings" width={1600} height={902} component={Settings}/>
    <Still id="Memory" width={1600} height={440} component={Memory}/>
  </>
}
registerRoot(Root);
