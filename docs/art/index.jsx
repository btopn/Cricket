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
function Root(){
  return <><Still id="Hero" width={1600} height={640} component={Hero}/><Still id="Flow" width={1600} height={640} component={Flow}/></>
}
registerRoot(Root);
