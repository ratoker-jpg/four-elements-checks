shader_type canvas_item;
render_mode blend_disabled,unshaded;
// Puts the strips of the film together. Under each strip, out of sight, lies the number of its frame: ten blocks, black or
// white (rts/film/film.ps1). While the numbers differ nothing is drawn and the last whole picture stays.
uniform sampler2D strip0:filter_nearest;
uniform sampler2D strip1:filter_nearest;
uniform sampler2D strip2:filter_nearest;
uniform sampler2D strip3:filter_nearest;
uniform sampler2D strip4:filter_nearest;
uniform sampler2D strip5:filter_nearest;
uniform sampler2D strip6:filter_nearest;
uniform sampler2D strip7:filter_nearest;
uniform sampler2D strip8:filter_nearest;
const int COUNT=9;
const int TALL=120;
const int STAMP=124;       // a line through the middle of the blocks
int high(int i){
	switch(i){
		case 0:return textureSize(strip0,0).y;
		case 1:return textureSize(strip1,0).y;
		case 2:return textureSize(strip2,0).y;
		case 3:return textureSize(strip3,0).y;
		case 4:return textureSize(strip4,0).y;
		case 5:return textureSize(strip5,0).y;
		case 6:return textureSize(strip6,0).y;
		case 7:return textureSize(strip7,0).y;
		case 8:return textureSize(strip8,0).y;
	}
	return 0;
}
vec4 at(int i,ivec2 p){
	switch(i){
		case 0:return texelFetch(strip0,p,0);
		case 1:return texelFetch(strip1,p,0);
		case 2:return texelFetch(strip2,p,0);
		case 3:return texelFetch(strip3,p,0);
		case 4:return texelFetch(strip4,p,0);
		case 5:return texelFetch(strip5,p,0);
		case 6:return texelFetch(strip6,p,0);
		case 7:return texelFetch(strip7,p,0);
		case 8:return texelFetch(strip8,p,0);
	}
	return vec4(0.);
}
int number(int i){
	int n=0;
	for(int k=0;k<10;k++)if(at(i,ivec2(k*16+8,STAMP)).g>.5)n|=1<<k;
	return n;
}
varying flat float whole;
void vertex(){
	whole=1.;
	for(int i=0;i<COUNT;i++)if(high(i)<STAMP)whole=0.;
	int first=number(0);
	for(int i=1;i<COUNT;i++)if(number(i)!=first)whole=0.;
}
void fragment(){
	if(whole<.5)discard;
	ivec2 p=ivec2(FRAGCOORD.xy);
	int n=p.y/TALL;
	COLOR=vec4(at(n,ivec2(p.x,p.y-n*TALL)).rgb,1.);
}
