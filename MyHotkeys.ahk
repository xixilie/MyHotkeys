#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
#ErrorStdOut UTF-8
#Warn All, StdOut
#MaxThreadsPerHotkey 1
#MaxThreadsBuffer False
ListLines False
KeyHistory 0

class UiaPtr {
    __New(p) {
        if !p
            throw Error("UIA element not available")
        this.Ptr := p
    }
    __Delete() {
        if this.HasOwnProp("Ptr") && this.Ptr
            ObjRelease(this.Ptr)
    }
}
class PriorityReader {
    __New() {
        if A_PtrSize != 8
            throw Error("请使用 64 位 AutoHotkey v2")
        this.ui := ComObject("{FF48DBA4-60EF-4201-AA87-54103EEF594E}", "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}")
        this.walker := this.GetPtr(14, this.ui)
        this.all := this.GetPtr(21, this.ui)
        this.cache := this.GetPtr(20, this.ui)
        for id in [30001,30003,30005,30012,30010,30022,30101,30102]
            ComCall(3,this.cache,"int",id)
    }
    GetPtr(i, item, args*) {
        args.Push("ptr*", &out := 0)
        ComCall(i,item,args*)
        return UiaPtr(out)
    }
    Num(item, i) {
        ComCall(i,item,"int*",&val:=0)
        return val
    }
    Str(item, i) {
        ComCall(i,item,"ptr*",&b:=0)
        if !b
            return ""
        try return StrGet(b,"UTF-16")
        finally DllCall("OleAut32\SysFreeString","ptr",b)
    }
    Rect(item, idx:=75) {
        buf := Buffer(16,0)
        ComCall(idx,item,"ptr",buf)
        x := NumGet(buf,0,"int"), y := NumGet(buf,4,"int")
        return {x:x,y:y,w:NumGet(buf,8,"int")-x,h:NumGet(buf,12,"int")-y}
    }
    ByName(name) {
        v := Buffer(24,0)
        b := DllCall("OleAut32\SysAllocString","wstr",name,"ptr")
        NumPut("ushort",8,v,0)
        NumPut("ptr",b,v,8)
        try return this.GetPtr(23,this.ui,"int",30005,"ptr",v)
        finally DllCall("OleAut32\SysFreeString","ptr",b)
    }
    Root(hwnd) {
        return this.GetPtr(6,this.ui,"ptr",hwnd)
    }
    Parent(el) {
        return this.GetPtr(3,this.walker,"ptr",el)
    }
    Children(el, scope:=4) {
        items := this.GetPtr(8,el,"int",scope,"ptr",this.all,"ptr",this.cache)
        n := this.Num(items,3)
        result := []
        loop n {
            a := this.GetPtr(4,items,"int",A_Index-1)
            p := this.Rect(a)
            p.type := this.Num(a,53), p.role := this.Str(a,77)
            p.off := this.Num(a,70), p.enabled := this.Num(a,60)
            p.css := this.Str(a,62), p.name := this.Str(a,55), p.aria := this.Str(a,78), p.el := a
            result.Push(p)
        }
        return result
    }
}

if A_Args.Length {
    if A_Args[1] = "--test" {
        try {
            RunTests()
            ExitApp(0)
        } catch as err {
            FileAppend("Test failed " err.Message " line " err.Line . Chr(10), "*", "UTF-8-RAW")
            ExitApp(1)
        }
    }
    if A_Args[1] = "--check" {
        try {
            CheckNow()
            ExitApp(0)
        } catch as err {
            FileAppend("Check failed " err.Message " line " err.Line . Chr(10), "*", "UTF-8-RAW")
            ExitApp(1)
        }
    }
    ExitApp(2)
}
; Register the global line-selection keys only during normal interactive use.
Hotkey("!a", SelectToLineStart)
Hotkey("!d", SelectToLineEnd)
A_IconTip := "MyHotkeys · Alt + A / D 选到行首 / 行尾 · ChatGPT 对话切换"
A_TrayMenu.Delete()
A_TrayMenu.Add("全局选到行首 · Alt + A", (*) => 0)
A_TrayMenu.Disable("全局选到行首 · Alt + A")
A_TrayMenu.Add("全局选到行尾 · Alt + D", (*) => 0)
A_TrayMenu.Disable("全局选到行尾 · Alt + D")
A_TrayMenu.Add("ChatGPT 上一条 / 下一条 · Ctrl + ↑ / ↓", (*) => 0)
A_TrayMenu.Disable("ChatGPT 上一条 / 下一条 · Ctrl + ↑ / ↓")
A_TrayMenu.Add()
A_TrayMenu.Add("暂停或恢复全部快捷键", ToggleKeys)
A_TrayMenu.Add("退出 MyHotkeys", (*) => ExitApp())
return

SelectToLineStart(*) {
    SendEvent "+{Home}"
}

SelectToLineEnd(*) {
    SendEvent "+{End}"
}

ToggleKeys(label, *) {
    Suspend(-1)
    A_TrayMenu.ToggleCheck(label)
    A_IconTip := A_IsSuspended ? "MyHotkeys · 已暂停" : "MyHotkeys · Alt + A / D 选到行首 / 行尾 · ChatGPT 对话切换"
}

IsChatWindow() {
    try {
        id := WinActive("ahk_exe ChatGPT.exe ahk_class Chrome_WidgetWin_1")
        if id && (WinGetStyle(id) & 0xC00000)
            return id
    }
    return 0
}
#HotIf IsChatWindow()
$^Up::MoveChat(-1)
$^Down::MoveChat(1)
#HotIf

ShowNote(msg) {
    ToolTip(msg)
    SetTimer(HideNote, -1450)
}
HideNote() {
    ToolTip()
}

MoveChat(step) {
    static busy := false, reader := 0
    if busy
        return
    busy := true
    try {
        id := IsChatWindow()
        if !id
            return
        if !reader
            reader := PriorityReader()
        view := SidebarRows(reader,id)
        rows := view.rows
        dest := NextRow(rows,step)
        if rows.Length < 2
            return
        btn := rows[dest]
        ; Never use screen coordinates to activate a row. Only invoke a named thread.
        if !StillSame(reader,btn,id)
            throw Error("列表正在变化，请再按一次")
        if btn.off || btn.y < view.top || btn.y+btn.h > view.bottom {
            ComCall(16,btn.el,"int",10017,"ptr*",&rawScroll:=0)
            if rawScroll {
                scroll := UiaPtr(rawScroll)
                ComCall(3,scroll)
                Sleep(65)
            }
        }
        invoke := reader.GetPtr(16,btn.el,"int",10000)
        if !StillSame(reader,btn,id,false)
            throw Error("对话列表已更新，请再按一次")
        ComCall(3,invoke)
    } catch as issue {
        reader := 0
        ShowNote(RegExMatch(issue.Message,"[\x{4E00}-\x{9FFF}]") ? issue.Message : "未能识别对话列表，请展开侧边栏")
    } finally {
        busy := false
    }
}
StillSame(rd,btn,hw,checkPos:=true) {
    if IsChatWindow()!=hw || !rd.Num(btn.el,28) || rd.Str(btn.el,23)!=btn.name
        return false
    if checkPos {
        pos := rd.Rect(btn.el,43)
        if Abs(pos.y-btn.y)>3 || Abs(pos.x-btn.x)>3
            return false
    }
    return IsChatWindow()=hw
}

; Get the left navigation area, without scanning or logging chat contents.
SidebarRows(reader,id) {
    root := reader.Root(id)
    for label in ["新聊天","New chat","新对话","新對話","新增聊天","活动视图","Activity view","优先事项","最近","Recents"] {
        cond := reader.ByName(label)
        ComCall(5,root,"int",4,"ptr",cond,"ptr*",&found:=0)
        if !found
            continue
        nav := UiaPtr(found)
        loop 7 {
            if reader.Num(nav,21)=50030
                break
            nav := reader.Parent(nav)
            if reader.Str(nav,45)="navigation" {
                bounds := reader.Rect(nav,43)
                if reader.Num(nav,38) || bounds.w<90
                    throw Error("请先展开侧边栏")
                return CollectRows(reader.Children(nav),bounds)
            }
        }
    }
    throw Error("没有找到 ChatGPT 对话侧边栏")
}

; In activity view, include chats under Priority and every date heading.
; In normal view, only include chats under Recents. Section headings,
; pinned folders, project buttons, menu and archive buttons are not chat rows.
CollectRows(items,nav) {
    mode := "", start := 0, stop := items.Length+1
    top := nav.y
    for k,item in items {
        if item.type=50008 && InStr(item.css,"priority-list") {
            mode := "activity", start := k
            break
        }
        if item.type=50020 && item.role="heading" && RegExMatch(item.name,"i)^(最近|最近聊天|最近的聊天|Recent|Recents|Recent chats)$") {
            mode := "recent", start := k
        }
        if item.type=50000 && InStr(item.css,"sidebar-item") && !InStr(item.css,"app-action-sidebar-thread-selected") && !start
            top := Max(top,item.y+item.h)
    }
    if !start
        throw Error("请展开最近列表或打开活动视图")
    if mode="recent" {
        for k,item in items {
            if k>start && item.type=50020 && item.role="heading" {
                stop := k
                break
            }
        }
    }
    rows := []
    for k,item in items {
        if k<=start || k>=stop || (item.type!=50000 && item.type!=50005)
            continue
        if item.name="" || !item.enabled || item.h<=0 || item.w<nav.w*0.55
            continue
        if !RegExMatch(item.css,"(?:^|\s)sidebar-item(?:\s|$)") || !InStr(item.css,"app-action-sidebar-thread-selected")
            continue
        if item.x<nav.x-3 || item.x+item.w>nav.x+nav.w+3
            continue
        if InStr(item.aria,"haspopup=menu") || InStr(item.aria,"haspopup=dialog")
            continue
        item.current := RegExMatch(item.aria,"i)(?:^|;)current=(page|true)(?:;|$)")!=0
        pos := rows.Length+1
        while pos>1 && rows[pos-1].y>item.y
            pos--
        if pos>1 && item.y=rows[pos-1].y
            throw Error("列表正在重新排列，请稍后再试")
        rows.InsertAt(pos,item)
    }
    if !rows.Length
        throw Error("当前视图中没有可切换的聊天")
    return {mode:mode,rows:rows,top:top,bottom:nav.y+nav.h}
}

NextRow(rows,step) {
    current := 0
    for k,row in rows {
        if row.current {
            if current
                throw Error("有多个高亮项，未切换")
            current := k
        }
    }
    if !current
        throw Error("请先选中列表中的一条聊天")
    return Mod(current-1+step+rows.Length,rows.Length)+1
}

CheckNow() {
    id := IsChatWindow()
    if !id
        throw Error("ChatGPT is not in the foreground")
    ui := PriorityReader()
    tick := A_TickCount
    view := SidebarRows(ui,id)
    rows := view.rows
    for row in rows
        pattern := ui.GetPtr(16,row.el,"int",10000)
    FileAppend("Mode=" view.mode " Rows=" rows.Length " Up=" NextRow(rows,-1) " Down=" NextRow(rows,1) " elapsed=" (A_TickCount-tick) "ms" Chr(10), "*", "UTF-8-RAW")
}

TestHeading(name,y) {
    return {type:50020,name:name,y:y,role:"heading",css:""}
}
TestRow(y,current:=false) {
    return {type:50000,x:146,y:y,w:351,h:45,off:y>710,enabled:1,name:"conversation",css:"group sidebar-item data-[app-action-sidebar-thread-selected=true]:bg",aria:current?"readonly=true;current=page":""}
}
RunTests() {
    nav := {x:134,y:119,w:390,h:610}
    folder := TestRow(407)
    folder.css := "group sidebar-item project"
    auxButton := TestRow(422)
    auxButton.w := 32
    pinned := TestHeading("置顶",369)
    items := [pinned,folder,TestHeading("项目",521),TestRow(570),TestHeading("最近",685),TestRow(829),TestRow(731,true),auxButton,TestRow(780),TestHeading("其他",900),TestRow(952)]
    normal := CollectRows(items,nav)
    if normal.mode!="recent" || normal.rows.Length!=3 || normal.rows[1].y!=731 || normal.rows[2].y!=780 || NextRow(normal.rows,-1)!=3 || NextRow(normal.rows,1)!=2
        throw Error("Recent list order or filter failed")
    items := [{type:50008,css:"@container/priority-list flex"},TestHeading("优先事项",369),TestHeading("今天",456),TestRow(501),TestRow(552,true),auxButton,TestHeading("昨天",638),TestRow(692),TestHeading("星期六",753),TestRow(824)]
    activity := CollectRows(items,nav)
    if activity.mode!="activity" || activity.rows.Length!=4 || activity.rows[3].y!=692 || NextRow(activity.rows,1)!=3
        throw Error("Date group boundary failed")
    items.InsertAt(3,TestRow(407))
    rows := CollectRows(items,nav).rows
    if rows.Length!=5 || NextRow(rows,-1)!=2
        throw Error("Priority inclusion failed")
    for i in [1,2,3,4,5] {
        for k,row in rows
            row.current:=i=k
        if NextRow(rows,-1)!=[5,1,2,3,4][i] || NextRow(rows,1)!=[2,3,4,5,1][i]
            throw Error("Wrap failed")
    }
    if NextRow([{current:true}],-1)!=1
        throw Error("Single item failed")
    for bad in [[{current:false}],[{current:true},{current:true}]] {
        caught:=false
        try NextRow(bad,1)
        catch
            caught:=true
        if !caught
            throw Error("Ambiguous selection")
    }
    FileAppend("PASS both views, empty priority, project and menu exclusion, row order, date boundaries, wrap, single item and uncertain selection" Chr(10),"*","UTF-8-RAW")
}
