import os, sys, uuid
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ovba_compress import compress as _good
from ms_ovba_compression.ms_ovba import MsOvba
MsOvba.compress = lambda self, data: _good(bytes(data))
from ms_ovba.vbaProject import VbaProject
from ms_ovba.Models.Entities.doc_module import DocModule
from ms_ovba.Models.Entities.std_module import StdModule
from ms_ovba.Views.project_ole_file import ProjectOleFile
from ms_ovba.Models.Entities.reference import Reference
from ms_ovba.Models.Entities.reference_registered import ReferenceRegistered
from ms_ovba.Models.Fields.libid_reference import LibidReference
d = sys.argv[1]; os.chdir(d)
for f in os.listdir('.'):
    if f.endswith('.new') or f.endswith('.bin'): os.remove(f)
p = VbaProject()
p.project_id = '{' + str(uuid.uuid4()).upper() + '}'
def doc(name, guid):
    m = DocModule(name); m.add_file(name + '.cls'); m.add_guid(uuid.UUID(guid)); m.normalize_file(); p.add_module(m)
doc('ThisWorkbook', '0002081900000000C000000000000046')
for n in ['Sheet1','Sheet2','Sheet3']:
    doc(n, '0002082000000000C000000000000046')
m = StdModule('ClockEngine'); m.add_file('ClockEngine.bas'); m.normalize_file(); p.add_module(m)
m = StdModule('ShareQR'); m.add_file('ShareQR.bas'); m.normalize_file(); p.add_module(m)
p.add_reference(Reference(ReferenceRegistered(LibidReference(uuid.UUID("0002043000000000C000000000000046"),"2.0","0","C:\\Windows\\System32\\stdole2.tlb","OLE Automation")),"stdole"))
p.add_reference(Reference(ReferenceRegistered(LibidReference(uuid.UUID("2DF8D04C5BFA101BBDE500AA0044DE52"),"2.0","0",r"C:\Program Files\Common Files\Microsoft Shared\OFFICE16\MSO.DLL","Microsoft Office 16.0 Object Library")),"Office"))
ProjectOleFile.write_file(p)
print(os.path.getsize('vbaProject.bin'))
