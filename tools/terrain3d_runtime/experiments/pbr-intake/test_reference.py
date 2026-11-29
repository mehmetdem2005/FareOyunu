import hashlib,tempfile,unittest,pathlib,copy
from PIL import Image
from validate import validate
class Tests(unittest.TestCase):
    def test_fixture_and_rejections(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=pathlib.Path(tmp)
            m={"license":"CC0-1.0","source_url":"https://example.invalid/fixture","source_id":"synthetic-test-only","normal_convention":"OpenGL","maps":{}}
            for k,mode in (("albedo","RGB"),("normal","RGB"),("roughness","L"),("height","I;16")):
                p=root/(k+".png"); Image.new(mode,(1024,1024)).save(p)
                m["maps"][k]={"file":p.name,"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"color_space":"srgb" if k=="albedo" else "linear"}
            self.assertTrue(validate(root,m))
            for key,val in (("license","unknown"),("normal_convention","DirectX")):
                bad=copy.deepcopy(m); bad[key]=val
                with self.assertRaises(ValueError): validate(root,bad)
            bad=copy.deepcopy(m); bad["maps"]["normal"]["color_space"]="srgb"
            with self.assertRaises(ValueError): validate(root,bad)
            bad=copy.deepcopy(m); bad["maps"]["height"]["sha256"]="bad"
            with self.assertRaises(ValueError): validate(root,bad)
if __name__=="__main__": unittest.main()
