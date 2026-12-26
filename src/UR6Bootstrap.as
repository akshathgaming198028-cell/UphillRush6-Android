package {
    import flash.display.DisplayObject;
    import flash.display.DisplayObjectContainer;
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.display.StageAlign;
    import flash.display.StageScaleMode;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.events.TouchEvent;
    import flash.events.KeyboardEvent;
    import flash.events.TimerEvent;
    import flash.net.URLRequest;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.ui.Multitouch;
    import flash.ui.MultitouchInputMode;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.text.TextFormatAlign;
    import flash.utils.Dictionary;
    import flash.utils.Timer;

    // The original SWF defines Main. Keep the Android entry point unique.
    public final class UR6Bootstrap extends Sprite {
        private var gameLoader:Loader;
        private var gameDomain:ApplicationDomain;
        private var poller:Timer;
        private var nativeOverlay:Sprite;
        private var controls:Sprite;
        private var buttons:Dictionary = new Dictionary();
        private var activeTouches:Dictionary = new Dictionary();
        private var keyHolds:Dictionary = new Dictionary();
        private var listenersInstalled:Boolean = false;
        private var initialResizeApplied:Boolean = false;
        private var controlsUseStageCoordinates:Boolean = true;
        private var lastGameplayMarker:DisplayObject;

        public function UR6Bootstrap() {
            if (stage == null) addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
            else startGame();
        }

        private function onAddedToStage(event:Event):void {
            removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
            startGame();
        }

        private function startGame():void {
            // Let the original Main + StarlingRoot resize code own the game surface.
            stage.scaleMode = StageScaleMode.NO_SCALE;
            stage.align = StageAlign.TOP_LEFT;
            stage.frameRate = 60;
            Multitouch.inputMode = MultitouchInputMode.TOUCH_POINT;

            gameDomain = new ApplicationDomain(ApplicationDomain.currentDomain);
            var context:LoaderContext = new LoaderContext(false, gameDomain);
            gameLoader = new Loader();
            gameLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
            gameLoader.contentLoaderInfo.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onSecurityError);
            gameLoader.contentLoaderInfo.addEventListener(Event.COMPLETE, onGameLoaded);
            gameLoader.load(new URLRequest("game.swf"), context);
            addChild(gameLoader);
        }

        private function onGameLoaded(event:Event):void {
            if (!listenersInstalled) {
                listenersInstalled = true;
                stage.addEventListener(Event.RESIZE, onStageResize);
                stage.addEventListener(Event.DEACTIVATE, onDeactivate);
                stage.addEventListener(TouchEvent.TOUCH_END, onTouchEnd, false, 1000);
                stage.addEventListener(TouchEvent.TOUCH_OUT, onTouchEnd, false, 1000);
            }
            poller = new Timer(150);
            poller.addEventListener(TimerEvent.TIMER, syncGameUi);
            poller.start();
            syncGameUi();
        }

        // The SWF already has a real GameWorld screen. Its in-game container
        // contains these named timeline objects; they do not exist on the menu.
        private function getGameRoot():DisplayObjectContainer {
            try {
                var rootClass:Class = gameDomain.getDefinition("Root") as Class;
                return rootClass["NativeMc"] as DisplayObjectContainer;
            } catch (error:Error) {
                return null;
            }
        }

        private function getGameplayMarker():DisplayObject {
            var gameRoot:DisplayObjectContainer = getGameRoot();
            if (!gameRoot) return null;
            var accelerate:DisplayObject = findNamed(gameRoot, "accelerate_mc", 0);
            var nitro:DisplayObject = findNamed(gameRoot, "nitroBar_mc", 0);
            return accelerate && nitro ? accelerate : null;
        }

        private function isGameplayActive():Boolean {
            return getGameplayMarker() != null;
        }

        private function readGameKeyText(keyName:String):String {
            try {
                var cookieClass:Class = gameDomain.getDefinition("mData.Cookie") as Class;
                var cookie:Object = cookieClass["instance"];
                var keyboard:Object = cookie["keyboard"];
                var entry:Object = keyboard[keyName];
                return entry ? String(entry["keyText"]).toUpperCase() : "";
            } catch (error:Error) {
                return "";
            }
        }

        // The original GameWorld writes desktop key names into its message_txt
        // hint fields. Replace only those key labels; the touch buttons provide
        // the visible Android control labels.
        private function getKeyboardHintTexts():Array {
            var keyNames:Array = ["up", "down", "left", "right", "space", "turbo",
                                  "map", "pause", "stunt1", "stunt2", "stunt3", "stunt4"];
            var hints:Array = [];
            for each (var keyName:String in keyNames) {
                var hint:String = readGameKeyText(keyName);
                if (hint.length > 0 && hints.indexOf(hint) < 0) hints.push(hint);
            }
            return hints;
        }

        private function hideKeyboardHints(parent:DisplayObjectContainer, depth:int, hints:Array):void {
            if (!parent || depth > 14) return;
            for (var i:int = 0; i < parent.numChildren; i++) {
                var child:DisplayObject = parent.getChildAt(i);
                if (child is TextField) {
                    var field:TextField = child as TextField;
                    if (field.name == "message_txt" && hints.indexOf(field.text.toUpperCase()) >= 0) {
                        field.text = "";
                    }
                }
                if (child is DisplayObjectContainer) {
                    hideKeyboardHints(child as DisplayObjectContainer, depth + 1, hints);
                }
            }
        }

        private function findNamed(parent:DisplayObjectContainer, target:String, depth:int):DisplayObject {
            if (!parent || depth > 14) return null;
            for (var i:int = 0; i < parent.numChildren; i++) {
                var child:DisplayObject = parent.getChildAt(i);
                if (child.name == target) return child;
                if (child is DisplayObjectContainer) {
                    var found:DisplayObject = findNamed(child as DisplayObjectContainer, target, depth + 1);
                    if (found) return found;
                }
            }
            return null;
        }

        private function getNativeOverlay():Sprite {
            try {
                var starlingClass:Class = gameDomain.getDefinition("starling.core.Starling") as Class;
                var starling:Object = starlingClass["current"];
                if (starling) {
                    var overlay:Sprite = starling["nativeOverlay"] as Sprite;
                    if (overlay) {
                        controlsUseStageCoordinates = true;
                        return overlay;
                    }
                }
            } catch (starlingError:Error) {
                // The original Flash renderer is the fallback when Stage3D is unavailable.
            }

            try {
                var rootClass:Class = gameDomain.getDefinition("Root") as Class;
                controlsUseStageCoordinates = false;
                return rootClass["NativeMc"] as Sprite;
            } catch (rootError:Error) {
                return null;
            }
        }

        private function readGameKey(keyName:String):uint {
            try {
                var cookieClass:Class = gameDomain.getDefinition("mData.Cookie") as Class;
                var cookie:Object = cookieClass["instance"];
                var keyboard:Object = cookie["keyboard"];
                var entry:Object = keyboard[keyName];
                if (!entry) return 0;
                return uint(entry["keyCode"]);
            } catch (error:Error) {
                return 0;
            }
        }

        private function keyBindingsReady():Boolean {
            return readGameKey("up") != 0 && readGameKey("down") != 0 &&
                   readGameKey("left") != 0 && readGameKey("right") != 0 &&
                   readGameKey("turbo") != 0 && readGameKey("space") != 0 &&
                   readGameKey("map") != 0 && readGameKey("pause") != 0;
        }

        private function syncGameUi(event:TimerEvent = null):void {
            if (!initialResizeApplied) initialResizeApplied = applyGameResize(null);
            var marker:DisplayObject = getGameplayMarker();
            var active:Boolean = marker != null;
            if (active && marker != lastGameplayMarker) {
                lastGameplayMarker = marker;
                hideKeyboardHints(getGameRoot(), 0, getKeyboardHintTexts());
            } else if (!active) {
                lastGameplayMarker = null;
            }
            if (active) {
                var currentOverlay:Sprite = getNativeOverlay();
                if (currentOverlay) {
                    if (!controls && keyBindingsReady()) buildControls(currentOverlay);
                    else if (controls && controls.parent != currentOverlay) currentOverlay.addChild(controls);
                }
            }

            if (controls) {
                controls.visible = active;
                if (!active) releaseAllKeys();
                layoutControls();
            }
        }

        private function buildControls(targetOverlay:Sprite):void {
            if (controls) return;
            nativeOverlay = targetOverlay;
            controls = new Sprite();
            controls.mouseChildren = true;
            controls.mouseEnabled = false;
            nativeOverlay.addChild(controls);

            // Read the user's actual saved key bindings from the game's Cookie.
            // M_GameControl listens for KEY_DOWN/KEY_UP on this same Stage.
            addButton("LEAN −", readGameKey("left"), "leanBack");
            addButton("LEAN +", readGameKey("right"), "leanForward");
            addButton("NITRO", readGameKey("turbo"), "nitro");
            addButton("GO", readGameKey("up"), "accelerate");
            addButton("REV", readGameKey("down"), "reverse");
            addButton("STUNT", readGameKey("space"), "stunt");
            addButton("MAP", readGameKey("map"), "map");
            addButton("PAUSE", readGameKey("pause"), "pause");
            layoutControls();
        }

        private function addButton(label:String, keyCode:uint, id:String):void {
            if (keyCode == 0) return;
            var button:Sprite = new Sprite();
            button.name = id;
            button.buttonMode = true;
            button.mouseEnabled = true;
            button.graphics.beginFill(0x101820, 0.68);
            button.graphics.lineStyle(2, 0xFFFFFF, 0.78);
            button.graphics.drawRoundRect(0, 0, 68, 58, 16, 16);
            button.graphics.endFill();

            var tf:TextField = new TextField();
            tf.defaultTextFormat = new TextFormat("_sans", 11, 0xFFFFFF, true, null, null, null, null, TextFormatAlign.CENTER);
            tf.width = 66;
            tf.height = 26;
            tf.x = 1;
            tf.y = 17;
            tf.selectable = false;
            tf.mouseEnabled = false;
            tf.text = label;
            button.addChild(tf);

            button.addEventListener(TouchEvent.TOUCH_BEGIN, function(e:TouchEvent):void {
                e.stopImmediatePropagation();
                if (activeTouches[e.touchPointID] == null) {
                    activeTouches[e.touchPointID] = keyCode;
                    pressKey(keyCode);
                }
            });
            controls.addChild(button);
            buttons[id] = button;
        }

        private function layoutControls():void {
            if (!controls || !stage) return;
            // Controls are authored in the SWF's 600x450 logical coordinate
            // space. The nativeOverlay needs the same scale as Main's root;
            // the Flash fallback parent already inherits that scale.
            var w:Number = 600;
            var h:Number = 450;
            if (controlsUseStageCoordinates) {
                controls.scaleX = stage.stageWidth / w;
                controls.scaleY = stage.stageHeight / h;
            } else {
                controls.scaleX = 1;
                controls.scaleY = 1;
            }
            place("leanBack", 18, h - 132);
            place("leanForward", 92, h - 132);
            place("nitro", 55, h - 66);
            place("accelerate", w - 166, h - 132);
            place("reverse", w - 92, h - 132);
            place("stunt", w - 92, h - 66);
            place("map", 18, 18);
            place("pause", w - 86, 18);
        }

        private function place(id:String, x:Number, y:Number):void {
            var button:Sprite = buttons[id] as Sprite;
            if (button) {
                button.x = x;
                button.y = y;
            }
        }

        private function pressKey(code:uint):void {
            var count:int = int(keyHolds[code]);
            keyHolds[code] = count + 1;
            if (count == 0) sendKey(code, true);
        }

        private function releaseKey(code:uint):void {
            var count:int = int(keyHolds[code]);
            if (count <= 1) {
                delete keyHolds[code];
                sendKey(code, false);
            } else {
                keyHolds[code] = count - 1;
            }
        }

        private function onTouchEnd(event:TouchEvent):void {
            var key:Object = activeTouches[event.touchPointID];
            if (key != null) {
                releaseKey(uint(key));
                delete activeTouches[event.touchPointID];
            }
        }

        private function releaseAllKeys():void {
            for (var id:Object in activeTouches) {
                releaseKey(uint(activeTouches[id]));
                delete activeTouches[id];
            }
            for (var code:Object in keyHolds) {
                sendKey(uint(code), false);
                delete keyHolds[code];
            }
        }

        private function onDeactivate(event:Event):void {
            releaseAllKeys();
        }

        // The SWF contains both resize handlers, but ABC inspection found no
        // registration for either one. Forward the real Android Stage resize
        // into the original Main and StarlingRoot methods.
        private function applyGameResize(event:Event):Boolean {
            var main:Object;
            try {
                var mainClass:Class = gameDomain.getDefinition("Main") as Class;
                main = mainClass["instance"];
                if (!main) return false;
                main["onResize"](event != null ? event : new Event(Event.RESIZE));
            } catch (mainError:Error) {
                return false;
            }

            // The Flash fallback has no Starling instance. In Stage3D mode,
            // StarlingRoot.init also calls adjustResize when its root is created.
            try {
                var starlingClass:Class = gameDomain.getDefinition("starling.core.Starling") as Class;
                var starling:Object = starlingClass["current"];
                if (starling && starling["root"]) starling["root"]["adjustResize"]();
            } catch (starlingError:Error) {
                // Main.onResize still correctly sizes the Flash renderer.
            }
            return true;
        }

        private function onStageResize(event:Event):void {
            initialResizeApplied = applyGameResize(event);
            layoutControls();
        }

        private function sendKey(code:uint, down:Boolean):void {
            if (!stage || code == 0) return;
            stage.dispatchEvent(new KeyboardEvent(
                down ? KeyboardEvent.KEY_DOWN : KeyboardEvent.KEY_UP,
                true, false, 0, code
            ));
        }

        private function onLoadError(event:IOErrorEvent):void {
            showError("Could not load game.swf\n" + event.text);
        }

        private function onSecurityError(event:SecurityErrorEvent):void {
            showError("SWF security error\n" + event.text);
        }

        private function showError(message:String):void {
            var label:TextField = new TextField();
            label.defaultTextFormat = new TextFormat("_sans", 18, 0xFFFFFF);
            label.width = stage.stageWidth > 0 ? stage.stageWidth : 800;
            label.height = 180;
            label.text = message;
            addChild(label);
        }
    }
}