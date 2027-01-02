// Local build only. Resolve the user's installed object definitions at build time.
// Neither a game asset nor a generated package belongs in the source distribution.
using Newtonsoft.Json.Linq;
using UAssetAPI;
using UAssetAPI.UnrealTypes;
using System.Security.Cryptography;
using System.Text;
if (args.Length != 2) throw new ArgumentException("Expected cooked input and staging directories");
const string folder = "Mods/IndustrialFrontier/";
const string items = "Items/ItemTypes/";
const string catalog = items + "MasterItemList";
const string printer = "Components_Small/Printer_Breadboards_T1";
const string rack = "Components_Medium/Storage_Medium";
const string rackIT = items + "Components/StorageRack_Medium";
const string button = "Components/Actuators/Actuator_Button";
const string buttonIT = items + "Actuators/Actuator_Button_IT";
const string metal = "Intermediates/", alloy = "Composites/";
var types = new (string id,string title,string hint,string first,string second,int cost,bool small)[] {
    ("IF_Roll","Conveyor","Create a junction from the pin, connect both platforms and press F on the module","Minables/Compound",metal+"Aluminum",0,true),
    ("IF_Junction","Splitter","One input, up to three alternating outputs",metal+"Aluminum",metal+"Copper",0,false),
    ("IF_Sorter","Merger","Up to three inputs, one output",metal+"Aluminum",metal+"Glass",0,false),
    ("IF_Logic","Programmable Router","Open the panel to set output filters",alloy+"NanoCarbonAlloy",alloy+"Diamond",0,false),
    ("IF_Filter","Conveyor Filter","Place in the filter panel below a resource sample",metal+"Plastic",metal+"Copper",0,true)
};
UAsset Load(string path) {
    var asset=new UAsset(Path.Combine(args[0],"Astro/Content/"+path+".uasset"),EngineVersion.VER_UE4_27);
    if(!asset.VerifyBinaryEquality()) throw new InvalidDataException("Unsupported cooked format: "+path);
    return asset;
}
void Write(UAsset a,string path){
    var file=Path.Combine(args[1],"Astro/Content/"+path+".uasset");
    Directory.CreateDirectory(Path.GetDirectoryName(file)!);
    a.Write(file);
    var result=new UAsset(file,EngineVersion.VER_UE4_27);
    if(result.Exports.Count!=a.Exports.Count || !result.VerifyBinaryEquality()) throw new InvalidDataException(path);
}
JObject Json(UAsset a)=>JObject.Parse(a.SerializeJson());
JToken Export(JToken a,string prop)=>a["Exports"]!.Single(e=>e["Data"]!.Any(t=>(string?)t["Name"]==prop));
JToken Field(JToken e,string prop)=>e["Data"]!.Single(t=>(string?)t["Name"]==prop);
int Import(JObject a,string path) {
    var imports=(JArray)a["Imports"]!;
    var names=(JArray)a["NameMap"]!;
    int Add(string name,string kind,string src,int outer){
        if(!names.Any(t=>(string?)t==name))names.Add(name);
        var item=imports.First(t=>(string?)t["ClassName"]==kind && (string?)t["ClassPackage"]==src).DeepClone();
        item["ObjectName"]=name;item["OuterIndex"]=outer;imports.Add(item);return -imports.Count;
    }
    int pkg=Add("/Game/"+path,"Package","/Script/CoreUObject",0);
    return Add(Path.GetFileName(path)+"_C","BlueprintGeneratedClass","/Script/Engine",pkg);
}
void AddEntry(JObject a,string field,string path){
    var e=Export(a,field);
    var list=(JArray)Field(e,field)["Value"]!;
    var row=list[0].DeepClone();
    int index=Import(a,path);
    row["Name"]=list.Count.ToString();row["Value"]=index;
    list.Add(row);
    ((JArray)e["CreateBeforeSerializationDependencies"]!).Add(index);
}
void Rename(UAsset a,string bp,string it,string id){
    string b=Path.GetFileName(bp),t=Path.GetFileName(it);
    var map=a.GetNameMapIndexList();
    for(int i=0;i<map.Count;i++){
        string n=map[i].ToString();
        string value=n=="/Game/"+bp?"/Game/"+folder+id:
            n=="/Game/"+it?"/Game/"+folder+id+"_IT":
            n.Replace(t+"_C",id+"_IT_C").Replace(b+"_C",id+"_C").Replace("ExecuteUbergraph_"+b,"ExecuteUbergraph_"+id);
        if(n!=value)a.SetNameReference(i,new FString(value));
    }
}
UAsset Materialize(JObject root,string? id=null){
    if(id!=null)root["PackageGuid"]=new Guid(SHA256.HashData(Encoding.UTF8.GetBytes(folder+id))[..16]).ToString("B");
    root["Generations"]![0]!["NameCount"]=root["NameMap"]!.Count();
    return UAsset.DeserializeJson(root.ToString(Newtonsoft.Json.Formatting.None));
}
void Text(JToken e,string property,string text){
    var t=Field(e,property);
    t["HistoryType"]="Base";t["TableId"]=null;t["Namespace"]="";t["Value"]="";
    t["CultureInvariantString"]=text;
}
var initial=Json(Load("InitialUnlocks_Generous"));
var master=Json(Load(catalog));
var fab=Json(Load(printer));
int group=40;
foreach(var spec in types){
    string bp=spec.small?button:rack, it=spec.small?buttonIT:rackIT;
    var type=Json(Load(it));
    var obj=Export(type,"PickupActor");
    var data=(JArray)obj["Data"]!;
    data.Where(p=>(string?)p["Name"]=="AltConstructionRecipe").ToList().ForEach(t=>t.Remove());
    Text(obj,"Name",spec.title);
    Text(obj,"TooltipSubtitle","INDUSTRIAL FRONTIER");
    Text(obj,"Description",spec.hint);
    var cat=Export(type,"UnlockCost");
    Field(cat,"UnlockCost")["Value"]=spec.cost;
    Field(cat,"CategorySequenceNumber")["Value"]=group++;
    var ingredients=(JArray)Field(obj,"ConstructionRecipe")["Value"]!.Single(x=>(string?)x["Name"]=="Ingredients")["Value"]!;
    var template=ingredients[0].DeepClone();ingredients.Clear();
    foreach(string res in new[]{spec.first,spec.second}){
        var part=template.DeepClone();
        int ix=Import(type,items+res);
        var values=part["Value"]!;
        values.Single(p=>(string?)p["Name"]=="ItemType")["Value"]=ix;
        values.Single(p=>(string?)p["Name"]=="Count")["Value"]=1.0;
        ingredients.Add(part);
        ((JArray)obj["CreateBeforeSerializationDependencies"]!).Add(ix);
    }
    var itemType=Materialize(type,spec.id+"_IT");
    Rename(itemType,bp,it,spec.id);
    var actor=Load(bp);
    if(spec.id!="IF_Filter"){
        // Retain the native signal pin and branch tool. Pressing Use on the
        // housing must not pulse every machine attached to the two branches.
        // Router Use is handled by the configuration panel, never StorageUse.
        var doc=Json(actor);
        var actions=(JArray)Field(Export(doc,"InputActionDelegateBindings"),"InputActionDelegateBindings")["Value"]!;
        if(actions.Count!=1 || !actions[0]!.ToString().Contains("InpActEvt_Use_"))
            throw new InvalidDataException("Unexpected actuator input map");
        ((JArray)doc["NameMap"]!).Add("IF_BuildPending");
        actions[0]!["Value"]!.Single(p=>(string?)p["Name"]=="InputActionName")["Value"]="IF_BuildPending";
        actor=Materialize(doc,spec.id);
    }
    actor.PackageGuid=new Guid(SHA256.HashData(Encoding.UTF8.GetBytes(folder+spec.id))[..16]);
    Rename(actor,bp,it,spec.id);
    Write(actor,folder+spec.id);
    Write(itemType,folder+spec.id+"_IT");
    AddEntry(initial,"ItemTypes",folder+spec.id+"_IT");
    AddEntry(master,"ItemTypes",folder+spec.id+"_IT");
    AddEntry(fab,"Blueprints",folder+spec.id);
    Console.WriteLine("Built "+spec.id);
}
Write(Materialize(initial),"InitialUnlocks_Generous");
Write(Materialize(master),catalog);
Write(Materialize(fab),printer);
