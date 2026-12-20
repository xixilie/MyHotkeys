#Requires AutoHotkey v2.0 64-bit
#SingleInstance Off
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
        this.navCondition := this.ByName("navigation",30101)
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
    ByName(name,prop:=30005) {
        v := Buffer(24,0)
        b := DllCall("OleAut32\SysAllocString","wstr",name,"ptr")
        NumPut("ushort",8,v,0)
        NumPut("ptr",b,v,8)
        try return this.GetPtr(23,this.ui,"int",prop,"ptr",v)
        finally DllCall("OleAut32\SysFreeString","ptr",b)
    }
    Root(hwnd) {
        return this.GetPtr(6,this.ui,"ptr",hwnd)
    }
    Same(a,b) {
        ComCall(3,this.ui,"ptr",a,"ptr",b,"int*",&same:=0)
        return !!same
    }
    Navigation(hwnd) {
        nav := this.GetPtr(5,this.Root(hwnd),"int",4,"ptr",this.navCondition)
        if this.Num(nav,38) || !InStr(this.Str(nav,30),"sidebar-foreground") || this.Rect(nav,43).w<90
            throw Error("请展开 ChatGPT 侧边栏")
        return nav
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



; Find the actual chat list. Never append other sections of the navigation tree.
FindChatList(items) {
    recent := false
    for it in items {
        if it.type=50008 && InStr(it.css,"priority-list")
            return {kind:"activity",list:it}
        if it.type=50020 && it.role="heading" {
            recent := RegExMatch(it.name,"i)^(最近|最近聊天|最近的聊天|Recent|Recents|Recent chats)$")!=0
            continue
        }
        if recent && it.type=50008
            return {kind:"recent",list:it}
    }
    throw Error("请展开最近列表或活动视图")
}

; Match the primary buttons to independent list-item rectangles before using
; an index. An incomplete match must never turn an ordinary step into a wrap.
CollectRows(items,bounds) {
    slots := [], buttons := [], rows := [], tail := false
    if bounds.w<80
        throw Error("侧边栏不可见")
    for it in items {
        if it.w<bounds.w*0.55
            continue
        if it.type=50007 {
            if it.name="" && (it.h<=5 || (InStr(it.css,"after:block") && InStr(it.css,"last:after:hidden"))) {
                tail := true
                continue
            }
            if tail
                throw Error("列表正在分页加载")
            slots.Push(it)
        } else if (it.type=50000 || it.type=50005) && InStr(it.css,"sidebar-item") {
            if !InStr(it.css,"app-action-sidebar-thread-selected") || !it.enabled || it.name="" || it.h<=0
                throw Error("聊天行尚未准备好")
            if InStr(it.aria,"haspopup=menu") || InStr(it.aria,"haspopup=dialog")
                throw Error("无法确认聊天行")
            buttons.Push(it)
        }
    }
    if !slots.Length || slots.Length!=buttons.Length
        throw Error("聊天列表尚未加载完整")
    taken := Map()
    for btn in buttons {
        match := 0
        for i,slot in slots {
            if Abs(slot.y-btn.y)<=3 && Abs(slot.h-btn.h)<=4 && Abs(slot.x-btn.x)<=5 && Abs(slot.w-btn.w)<=6 {
                if match
                    throw Error("聊天行正在重排")
                match := i
            }
        }
        if !match || taken.Has(match) || btn.x<bounds.x-4 || btn.x+btn.w>bounds.x+bounds.w+4
            throw Error("未能核对聊天行位置")
        taken[match] := true
        btn.current := RegExMatch(btn.aria,"i)(?:^|;)current=(page|true)(?:;|$)")!=0
        pos := rows.Length+1
        while pos>1 && rows[pos-1].y>btn.y
            pos--
        rows.InsertAt(pos,btn)
    }
    current := 0
    for i,btn in rows {
        if i>1 && btn.y<rows[i-1].y+rows[i-1].h-4
            throw Error("聊天行发生重叠")
        if btn.current {
            if current
                throw Error("高亮不唯一，已停止切换")
            current := i
        }
    }
    if !current
        throw Error("请先选中当前列表中的对话")
    return {rows:rows,idx:current,tail:tail}
}

NextRow(view,step) {
    n := view.rows.Length
    return Mod(view.idx-1+step+n,n)+1
}

class DesktopList {
    __New(id) {
        this.id := id
        this.ui := PriorityReader()
        this.nav := this.ui.Navigation(id)
    }
    Active() {
        return !A_IsSuspended && IsChatWindow()=this.id
    }
    Read() {
        ui := this.ui
        if !this.Active() || ui.Num(this.nav,38)
            throw Error("当前窗口已变化")
        bounds := ui.Rect(this.nav,43)
        if bounds.w<90
            throw Error("请展开侧边栏")
        group := FindChatList(ui.Children(this.nav))
        view := CollectRows(ui.Children(group.list.el),group.list)
        view.mode := group.kind
        view.top := bounds.y+Min(175,Round(bounds.h*0.15))
        view.bottom := bounds.y+bounds.h
        return view
    }
    Same(a,b) {
        return a.name==b.name && this.ui.Same(a.el,b.el)
    }
    Scroll(btn) {
        if !this.Active()
            throw Error("窗口已切换")
        scroll := this.ui.GetPtr(16,btn.el,"int",10017)
        ComCall(3,scroll)
    }
    Invoke(btn) {
        ui := this.ui
        op := ui.GetPtr(16,btn.el,"int",10000)
        now := ui.Rect(btn.el,43)
        if Abs(now.y-btn.y)>3 || Abs(now.x-btn.x)>3 || !(ui.Str(btn.el,23)==btn.name)
            throw Error("目标行已移动")
        if !ui.Num(btn.el,28) || ui.Num(btn.el,38) || !this.Active()
            throw Error("目标不可用")
        ComCall(3,op)
    }
}


; Only pre-click decisions are retried. After Invoke, poll for confirmation
; instead of clicking a second time when the application is slow.
class ChatNavigator {
    __New(adapter) {
        this.adapter := adapter
        this.mode := ""
        this.last := false
    }
    RequireFocus() {
        if !this.adapter.Active()
            throw Error("窗口已切换")
    }
    Read() {
        this.RequireFocus()
        view := this.adapter.Read()
        if this.mode!="" && this.mode!=view.mode
            throw Error("视图已切换")
        this.mode := view.mode
        return view
    }
    Prepare(step) {
        a := this.adapter
        source := this.last
        probeTail := true
        reason := "聊天列表仍在变化"
        started := A_TickCount
        loop 8 {
            this.RequireFocus()
            if A_TickCount-started>1800
                break
            try {
                before := this.Read()
                if before.rows.Length<2
                    return false
                origin := before.rows[before.idx]
                if !IsObject(source)
                    source := origin
                if !a.Same(source,origin)
                    throw Error("当前选择已变化")
                ; At a load sentinel allow an additional page to appear before wrapping.
                if probeTail && step=1 && before.tail && before.idx=before.rows.Length {
                    probeTail := false
                    a.Scroll(origin)
                    loop 7 {
                        Sleep(85)
                        more := this.Read()
                        if more.rows.Length!=before.rows.Length || !more.tail
                            break
                    }
                    continue
                }
                target := before.rows[NextRow(before,step)]
                if target.off || target.y<before.top || target.y+target.h>before.bottom {
                    a.Scroll(target)
                    Sleep(60)
                }
                after := this.Read()
                candidate := after.rows[NextRow(after,step)]
                if after.rows.Length>1 && !candidate.off && a.Same(source,after.rows[after.idx]) && a.Same(target,candidate) {
                    this.RequireFocus()
                    return candidate
                }
            } catch as problem {
                reason := problem.Message
            }
            Sleep(Min(150,35*A_Index))
        }
        throw Error(reason)
    }
    Move(step) {
        a := this.adapter
        target := this.Prepare(step)
        if !IsObject(target)
            return
        this.RequireFocus()
        a.Invoke(target)
        start := A_TickCount
        loop {
            this.RequireFocus()
            Sleep(30)
            try {
                after := this.Read()
                if a.Same(target,after.rows[after.idx]) {
                    this.last := after.rows[after.idx]
                    return
                }
            }
            if A_TickCount-start>1700
                throw Error("切换结果未确认，已停止后续按键")
        }
    }
}

class ChatKeys {
    __New() {
        this.pending := []
        this.held := Map(-1,false,1,false)
        this.working := false
        this.window := 0
        this.guard := 0
        this.generation := 0
        this.process := ObjBindMethod(this,"Drain")
    }
    Applies() {
        id := IsChatWindow()
        if !id
            return false
        ; A resizable window alone does not identify the ChatGPT sidebar.
        try {
            if !this.guard
                this.guard := PriorityReader()
            this.guard.Navigation(id)
            return IsChatWindow()=id
        } catch {
            this.guard := 0
            return false
        }
    }
    Release(direction) {
        this.held[direction] := false
    }
    Clear() {
        this.pending := []
        this.window := 0
        this.held[-1] := this.held[1] := false
        this.generation++
    }
    Add(step,id) {
        if this.held[step] || !id
            return false
        if this.window && this.window!=id
            this.Clear()
        if this.pending.Length>=16
            return false
        this.window := id
        this.held[step] := true
        this.pending.Push(step)
        return true
    }
    Enqueue(step) {
        Critical("On")
        if this.pending.Length>=16 && !this.held[step] {
            ShowNote("最多排队 16 次，请稍候")
            return
        }
        if this.Add(step,IsChatWindow()) && !this.working
            SetTimer(this.process,-1)
    }
    Drain() {
        if this.working || !this.pending.Length
            return
        this.working := true
        generation := this.generation
        try {
            desktop := DesktopList(this.window)
            nav := ChatNavigator(desktop)
            while generation=this.generation && this.pending.Length {
                step := this.pending.RemoveAt(1)
                nav.Move(step)
            }
        } catch as issue {
            this.Clear()
            if !A_IsSuspended && IsChatWindow()
                ShowNote(RegExMatch(issue.Message,"[\x{4E00}-\x{9FFF}]") ? issue.Message : "列表变化中，已停止切换")
        } finally {
            Critical("On")
            this.working := false
            if this.pending.Length
                SetTimer(this.process,-1)
            else
                this.window := 0
        }
    }
}


; The test adapter uses only synthetic rows and never opens an actual chat.
class TestList {
    __New() {
        this.focus := true
        this.order := [1,2,3,4]
        this.selected := 2
        this.request := 0
        this.waits := 0
        this.reads := 0
        this.clicks := []
        this.reorder := false
        this.moveOnScroll := false
        this.changeView := false
        this.newSelection := false
        this.more := false
        this.scrolled := false
        this.fail := false
        this.loseFocus := false
    }
    Active() => this.focus
    Same(a,b) => a.el=b.el
    Read() {
        this.reads++
        if this.reads=2 && this.reorder
            this.order := [3,2,1,4]
        if this.newSelection && this.reads=2
            this.selected := 1
        if this.loseFocus && this.reads>=2
            this.focus := false
        if this.request && !this.fail {
            if this.waits>0
                this.waits--
            else {
                this.selected := this.request
                this.request := 0
            }
        }
        rows := [], selected := 0
        for i,id in this.order {
            if id=this.selected
                selected := i
            rows.Push({el:id,name:"identical title",y:100*i,h:40,off:this.moveOnScroll && !this.scrolled})
        }
        return {rows:rows,idx:selected,mode:(this.changeView && this.reads>1)?"recent":"activity",top:0,bottom:1000,tail:this.more}
    }
    Scroll(row) {
        if this.moveOnScroll
            this.order := [1,2,4,3]
        if this.more {
            this.order.Push(5)
            this.more := false
        }
        this.scrolled := true
    }
    Invoke(row) {
        this.clicks.Push(row.el)
        this.request := row.el
        this.waits := 2
    }
}

Expect(ok,reason) {
    if !ok
        throw Error(reason)
}
TestButton(y,selected:=false) {
    return {type:50000,x:10,y:y,w:300,h:42,off:false,enabled:true,name:"sample",css:"sidebar-item app-action-sidebar-thread-selected",aria:selected?"current=page":""}
}
TestSlot(y) {
    return {type:50007,x:10,y:y,w:300,h:43,name:"sample"}
}
RequireRejection(fn) {
    try fn.Call()
    catch
        return
    throw Error("Unexpected acceptance")
}
RunTests() {
    Expect(IsMainStyle(0x14C70000) && IsMainStyle(0x15070000) && !IsMainStyle(0x14000000) && !IsMainStyle(0x90040000),"window scope")
    nav := {x:10,w:300}
    header := {type:50020,role:"heading",name:"最近",w:65}
    normal := {type:50008,css:"flex flex-col"}
    activity := {type:50008,css:"@container/priority-list flex"}
    Expect(FindChatList([normal,header,normal]).kind="recent","recent mode")
    Expect(FindChatList([normal,activity]).kind="activity","activity mode")
    RequireRejection((*)=>FindChatList([header,{type:50020,role:"heading",name:"Other"},normal]))
    data := [header,TestSlot(460),TestButton(460),TestSlot(300),TestButton(300,true),TestSlot(200),TestButton(200),{type:50000,w:25},{type:50007,w:300,h:2,name:""}]
    v := CollectRows(data,nav)
    Expect(v.tail && v.idx=2 && v.rows.Length=3 && v.rows[1].y=200 && v.rows[3].y=460,"visual order and placeholder")
    data[8]:={type:50007,w:300,h:73,name:"",css:"flex gap-1 py-1 after:block last:after:hidden"}
    Expect(CollectRows(data,nav).tail,"recent list footer")
    data[7].css := "sidebar-item"
    RequireRejection((*)=>CollectRows(data,nav))
    data[7] := TestButton(200)
    data[3].enabled := false
    RequireRejection((*)=>CollectRows(data,nav))
    data[3] := TestButton(460,true)
    RequireRejection((*)=>CollectRows(data,nav))
    data[3] := TestButton(460)
    data[5].aria := ""
    RequireRejection((*)=>CollectRows(data,nav))
    data[5] := TestButton(300,true)
    data.RemoveAt(6)
    RequireRejection((*)=>CollectRows(data,nav))
    data := [TestSlot(300),TestButton(300,true),TestSlot(300),TestButton(300)]
    RequireRejection((*)=>CollectRows(data,nav))
    loop 100 {
        total := A_Index
        v := {rows:[],idx:1}
        v.rows.Length := total
        loop total {
            i := A_Index, v.idx := i
            Expect(NextRow(v,-1)=(i=1?total:i-1) && NextRow(v,1)=(i=total?1:i+1),"direction")
        }
    }
    q := ChatKeys()
    Expect(q.Add(1,99) && !q.Add(1,99),"ignore held key")
    q.Release(1)
    Expect(q.Add(1,99) && q.Add(-1,99),"rapid keys")
    a := TestList(), logic := ChatNavigator(a)
    while q.pending.Length
        logic.Move(q.pending.RemoveAt(1))
    Expect(a.clicks.Length=3 && a.clicks[1]=3 && a.clicks[2]=4 && a.clicks[3]=3,"queue and delayed highlights")
    q.Clear()
    loop 16 {
        Expect(q.Add(1,99),"queue capacity")
        q.Release(1)
    }
    Expect(!q.Add(1,99),"queue overflow")
    q.Clear()
    a := TestList(), a.reorder:=true
    ChatNavigator(a).Move(-1)
    Expect(a.selected=3 && a.clicks.Length=1,"reorder before click")
    a := TestList(), a.moveOnScroll:=true
    ChatNavigator(a).Move(1)
    Expect(a.selected=4 && a.scrolled && a.clicks.Length=1,"reorder after scroll")
    a := TestList(), a.more:=true, a.selected:=4
    ChatNavigator(a).Move(1)
    Expect(a.selected=5,"page arrival")
    a := TestList(), a.loseFocus:=true
    RequireRejection((*)=>ChatNavigator(a).Move(1))
    Expect(!a.clicks.Length,"lost focus")
    a := TestList(), a.changeView:=true
    RequireRejection((*)=>ChatNavigator(a).Move(1))
    Expect(!a.clicks.Length,"mode switched")
    a := TestList(), a.newSelection:=true
    RequireRejection((*)=>ChatNavigator(a).Move(1))
    Expect(!a.clicks.Length,"selection changed")
    a := TestList(), a.fail:=true
    RequireRejection((*)=>ChatNavigator(a).Move(1))
    Expect(a.clicks.Length=1,"no second click after timeout")
    FileAppend("PASS: 10100 direction checks, normal and maximized windows, both views, gaps, overlap, selection, pagination, queue, reorder, focus, timeout" Chr(10),"*","UTF-8-RAW")
}


; Diagnostics exit before taking the interactive lock or registering keys.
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

; Prevent competing copies in the same Windows session, including separate paths.
appLock := DllCall("Kernel32\CreateMutexW","ptr",0,"int",0,"str","Local\MyHotkeys.ChatGPT.Sidebar.1","ptr")
if !appLock || A_LastError=183
    ExitApp(0)
Thread("Interrupt",0)
controller := ChatKeys()
Hotkey("!a", SelectToLineStart)
Hotkey("!d", SelectToLineEnd)
HotIf((*) => controller.Applies())
Hotkey("$^Up", (*) => controller.Enqueue(-1))
Hotkey("$^Down", (*) => controller.Enqueue(1))
; Only listen for releases of the two arrow keys held by this utility.
HotIf((*) => controller.held[-1])
Hotkey("~*Up Up", (*) => controller.Release(-1))
HotIf((*) => controller.held[1])
Hotkey("~*Down Up", (*) => controller.Release(1))
HotIf()
A_IconTip := "MyHotkeys 1.2.0 · Alt + A / D 选到行首 / 行尾 · ChatGPT 对话切换"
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
    global controller
    controller.Clear()
    Suspend(-1)
    A_TrayMenu.ToggleCheck(label)
    A_IconTip := A_IsSuspended ? "MyHotkeys · 已暂停" : "MyHotkeys 1.2.0 · Alt + A / D 选到行首 / 行尾 · ChatGPT 对话切换"
}

; Frameless Electron main windows can lose WS_CAPTION when maximized.
; Keep resizable main windows, while excluding floating pets and other popups.
IsMainStyle(style) {
    return !(style & 0xC0000000) && ((style & 0x00C00000) = 0x00C00000 || (style & 0x00040000) != 0)
}

IsChatWindow() {
    try {
        id := WinActive("ahk_exe ChatGPT.exe ahk_class Chrome_WidgetWin_1")
        if id && IsMainStyle(WinGetStyle(id))
            return id
    }
    return 0
}

ShowNote(msg) {
    ToolTip(msg)
    SetTimer(HideNote, -1450)
}
HideNote() {
    ToolTip()
}



CheckNow() {
    id := IsChatWindow()
    if !id
        throw Error("ChatGPT is not in the foreground")
    desktop := DesktopList(id)
    tick := A_TickCount
    first := desktop.Read()
    view := desktop.Read()
    for row in view.rows
        op := desktop.ui.GetPtr(16,row.el,"int",10000)
    if !desktop.Same(first.rows[first.idx],view.rows[view.idx])
        throw Error("Selection changed")
    FileAppend("Mode=" view.mode " Rows=" view.rows.Length " Selected=" view.idx " Up=" NextRow(view,-1) " Down=" NextRow(view,1) " ms=" A_TickCount-tick Chr(10),"*","UTF-8-RAW")
}

