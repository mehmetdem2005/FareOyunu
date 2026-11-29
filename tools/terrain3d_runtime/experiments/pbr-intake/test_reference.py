import hashlib,tempfile,unittest,pathlib,copy
from PIL import Image
from validate import validate,pack
class Tests(unittest.TestCase):
    def test_fixture_and_rejections(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=pathlib.Path(tmp)
            m={"license":"CC0-1.0","source_url":"https://example.invalid/fixture","source_id":"synthetic-test-only","normal_convention":"OpenGL","maps":{}}
            for k,mode in (("albedo","RGB"),("normal","RGB"),("roughness","L"),("height","I;16")):
                p=root/(k+".png"); Image.new(mode,(1024,1024)).save(p)
                m["maps"][k]={"file":p.name,"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"color_space":"srgb" if k=="albedo" else "linear"}
            self.assertTrue(validate(root,m))
            for k,mode,val in (("albedo","RGB",(11,22,33)),("normal","RGB",(128,129,255)),("roughness","L",77),("height","I;16",32768)):
                p=root/(k+".png"); Image.new(mode,(1024,1024),val).save(p)
                m["maps"][k]["sha256"]=hashlib.sha256(p.read_bytes()).hexdigest()
            packed=pack(root,m,root/"packed")
            self.assertEqual(len(packed),2)
            with Image.open(root/"packed/albedo_height.png") as im:
                self.assertEqual(im.getpixel((500,500)),(11,22,33,128))
            with Image.open(root/"packed/normal_roughness.png") as im:
                self.assertEqual(im.getpixel((500,500)),(128,129,255,77))
            with self.assertRaises(FileExistsError): pack(root,m,root/"packed")
            for key,val in (("license","unknown"),("normal_convention","DirectX")):
                bad=copy.deepcopy(m); bad[key]=val
                with self.assertRaises(ValueError): validate(root,bad)
            bad=copy.deepcopy(m); bad["maps"]["normal"]["color_space"]="srgb"
            with self.assertRaises(ValueError): validate(root,bad)
            bad=copy.deepcopy(m); bad["maps"]["height"]["sha256"]="bad"
            with self.assertRaises(ValueError): validate(root,bad)
    def test_api_map_selection(self):
        from fetch_polyhaven import select_map
        entry={"1k":{"png":{"url":"https://dl.polyhaven.org/test.png"}}}
        info={k:entry for k in ("Diffuse","nor_gl","Rough","Displacement")}
        for kind in ("albedo","normal","roughness","height"):
            self.assertEqual(select_map(info,kind),entry["1k"]["png"])
        with self.assertRaises(ValueError): select_map({"nor_dx":entry},"normal")
        with self.assertRaises(ValueError): select_map({"Diffuse":{"2k":entry["1k"]}},"albedo")
    def test_real_png_normalization(self):
        from fetch_polyhaven import normalize_source
        import io
        with tempfile.TemporaryDirectory() as tmp:
            root=pathlib.Path(tmp)
            for kind,mode,value,wanted in (("albedo","RGBA",(21,22,23,255),(21,22,23)),("roughness","RGB",(77,77,77),77),("height","I;16",32768,32768)):
                buf=io.BytesIO();Image.new(mode,(1024,1024),value).save(buf,format="PNG")
                dst=root/(kind+".png")
                normalize_source(buf.getvalue(),kind,dst)
                with Image.open(dst) as im:self.assertEqual(im.getpixel((0,0)),wanted)
            buf=io.BytesIO();Image.new("L",(1024,1024),128).save(buf,format="PNG")
            with self.assertRaises(ValueError):normalize_source(buf.getvalue(),"height",root/"bad.png")
if __name__=="__main__": unittest.main()
