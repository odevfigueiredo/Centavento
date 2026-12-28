// Execute na raiz do projeto com Node.js e sharp.
const fs = require("node:fs");
const sharp = require("sharp");
const logo = fs.readFileSync("app/assets/branding/centavento.svg","utf8").trim();
const path = logo.match(/<path d="([^"]+)"/)[1];
const green = logo.match(/fill="(#[A-F0-9]+)"/)[1];
const palette = [...fs.readFileSync("app/lib/lume/brand.dart","utf8").matchAll(/\((?:centaventoGreen|Color\(0xFF([A-F0-9]+)\)), '[^']+', '(\w+)'\)/g)];
if (palette.length !== 10) throw Error("Confira as cores do ícone");
const resources = "app/android/app/src/main/res";
const write = (name, text) => fs.writeFileSync(resources + "/" + name, text + "\n");
const png = size => sharp(Buffer.from(logo),{density:144}).resize(size,size).png().toBuffer();
async function generate() {
  fs.writeFileSync("app/assets/branding/centavento.png",await png(1024));
  fs.writeFileSync("server/web/centavento.svg",logo+"\n");
  const sizes = [16,20,24,32,40,48,64,96,128,256];
  const header = Buffer.alloc(6+sizes.length*16);
  header.writeUInt16LE(1,2);
  header.writeUInt16LE(sizes.length,4);
  const images = [header];
  let offset=header.length;
  for (const [i, size] of sizes.entries()) {
    const bytes=await png(size), pos=6+16*i;
    header[pos]=header[pos+1]=size%256;
    header.writeUInt16LE(1,pos+4);
    header.writeUInt16LE(32,pos+6);
    header.writeUInt32LE(bytes.length,pos+8);
    header.writeUInt32LE(offset,pos+12);
    offset+=bytes.length;
    images.push(bytes);
  }
  fs.writeFileSync("app/windows/runner/resources/centavento.ico", Buffer.concat(images));
  let colors='<resources>\n    <color name="centavento_icon_background">#081610</color>\n';
  const vector = (ink,scale,pixels) => {
    const inset=(100-100*scale)/2;
    return `<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="${pixels}dp" android:height="${pixels}dp"
    android:viewportWidth="100" android:viewportHeight="100">
    <group android:scaleX="${scale}" android:scaleY="${scale}" android:translateX="${inset}" android:translateY="${inset}">
        <path android:fillColor="${ink}" android:pathData="${path}"/>
    </group>
</vector>`;
  };
  fs.writeFileSync("app/windows/runner/resources/app_icon.ico", Buffer.concat(images));
  const flat = async(size, ink, scale=1) => {
    const side=Math.round(size*scale);
    const mark=await sharp(Buffer.from(logo.replaceAll(green,ink))).resize(side,side).png().toBuffer();
    return sharp({create:{width:size,height:size,channels:4,background:"#00000000"}}).composite([{input:mark}]).png().toBuffer();
  };
  fs.writeFileSync(resources+"/drawable/notification_icon_android2.png",await flat(96,"#FFFFFF"));
  fs.writeFileSync(resources+"/drawable-nodpi/centavento_foreground.png",await flat(432,green,.63));
  for (const [density,factor] of Object.entries({mdpi:1,hdpi:1.5,xhdpi:2,xxhdpi:3,xxxhdpi:4})) {
    const root=resources+"/mipmap-"+density+"/ic_";
    const icon=await png(factor*48);
    fs.writeFileSync(root+"centavento_emerald.png",icon);
    fs.writeFileSync(root+"launcher.png",icon);
    fs.writeFileSync(root+"launcher_foreground.png",await flat(factor*108,green,.63));
    fs.writeFileSync(root+"launcher_monochrome.png",await flat(factor*108,"#FFFFFF",.63));
    fs.writeFileSync(root+"launcher_background.png",await sharp({create:{width:1,height:1,channels:4,background:"#081610"}}).png().toBuffer());
  }
  write("drawable/centavento_mono.xml",vector("#FFFFFF",.63,108));
  for(const [,hex,tag] of palette) {
    const id = "centavento_"+tag.toLowerCase();
    const name="ic_"+id;
    colors+=`    <color name="${id}">${hex?'#'+hex:green}</color>\n`;
    write("drawable/"+id+".xml",vector("@color/"+id,.63,108));
    if(tag!=="Emerald") write("mipmap-anydpi/"+name+".xml",vector("@color/"+id,1,48));
    write("mipmap-anydpi-v26/"+name+".xml",`<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/centavento_icon_background"/>
    <foreground android:drawable="@drawable/${id}"/>
    <monochrome android:drawable="@drawable/centavento_mono"/>
</adaptive-icon>`);
  }
  write("values/centavento_icon.xml",colors+"</resources>");
}
generate().catch((err)=>{console.error(err);process.exitCode=1});
