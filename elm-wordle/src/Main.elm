module Main exposing (main)

import Array exposing (Array)
import Browser
import Browser.Events
import Dict exposing (Dict)
import Html exposing (Html, button, div, node, text)
import Html.Attributes exposing (class, classList)
import Html.Events exposing (onClick)
import Json.Decode as Decode exposing (Decoder)
import Random
import Words


wordLength : Int
wordLength =
    5


maxGuesses : Int
maxGuesses =
    6



-- MODEL


type LetterResult
    = Correct
    | Present
    | Absent


type alias EvaluatedGuess =
    List ( Char, LetterResult )


type GameStatus
    = Playing
    | Won
    | Lost


type alias Model =
    { target : String
    , guesses : List EvaluatedGuess
    , current : Array (Maybe Char)
    , selected : Int
    , status : GameStatus
    , message : Maybe String
    }


init : () -> ( Model, Cmd Msg )
init _ =
    ( { target = ""
      , guesses = []
      , current = Array.repeat wordLength Nothing
      , selected = 0
      , status = Playing
      , message = Just "Loading word..."
      }
    , pickRandomWord
    )


pickRandomWord : Cmd Msg
pickRandomWord =
    Random.generate PickedWord (Random.int 0 (List.length Words.answers - 1))



-- UPDATE


type Msg
    = PickedWord Int
    | SelectCell Int
    | LetterKey Char
    | Backspace
    | ArrowLeft
    | ArrowRight
    | SubmitGuess
    | NewGame
    | Ignore


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        PickedWord index ->
            ( { model
                | target =
                    Words.answers
                        |> Array.fromList
                        |> Array.get index
                        |> Maybe.withDefault "APPLE"
                , message = Nothing
              }
            , Cmd.none
            )

        SelectCell index ->
            if model.status == Playing then
                ( { model | selected = clampIndex index }, Cmd.none )

            else
                ( model, Cmd.none )

        LetterKey letter ->
            if model.status /= Playing then
                ( model, Cmd.none )

            else
                let
                    updatedCurrent =
                        Array.set model.selected (Just letter) model.current

                    nextSelected =
                        nextEmptyCell updatedCurrent model.selected
                in
                ( { model
                    | current = updatedCurrent
                    , selected = nextSelected
                    , message = Nothing
                  }
                , Cmd.none
                )

        Backspace ->
            if model.status /= Playing then
                ( model, Cmd.none )

            else
                case Array.get model.selected model.current of
                    Just (Just _) ->
                        ( { model
                            | current = Array.set model.selected Nothing model.current
                            , message = Nothing
                          }
                        , Cmd.none
                        )

                    _ ->
                        let
                            prevIndex =
                                clampIndex (model.selected - 1)
                        in
                        ( { model
                            | current = Array.set prevIndex Nothing model.current
                            , selected = prevIndex
                            , message = Nothing
                          }
                        , Cmd.none
                        )

        ArrowLeft ->
            ( { model | selected = clampIndex (model.selected - 1) }, Cmd.none )

        ArrowRight ->
            ( { model | selected = clampIndex (model.selected + 1) }, Cmd.none )

        SubmitGuess ->
            if model.status /= Playing then
                ( model, Cmd.none )

            else
                submitGuess model

        NewGame ->
            ( { model
                | target = ""
                , guesses = []
                , current = Array.repeat wordLength Nothing
                , selected = 0
                , status = Playing
                , message = Just "Loading word..."
              }
            , pickRandomWord
            )

        Ignore ->
            ( model, Cmd.none )


clampIndex : Int -> Int
clampIndex index =
    clamp 0 (wordLength - 1) index


{-| Starting just after `from`, find the next empty cell (wrapping around).
Falls back to `from` itself if every cell is already filled.
-}
nextEmptyCell : Array (Maybe Char) -> Int -> Int
nextEmptyCell letters from =
    let
        isEmptyAt i =
            Array.get i letters == Just Nothing

        candidates =
            List.range 1 (wordLength - 1)
                |> List.map (\offset -> modBy wordLength (from + offset))
    in
    candidates
        |> List.filter isEmptyAt
        |> List.head
        |> Maybe.withDefault from


currentWord : Model -> Maybe String
currentWord model =
    model.current
        |> Array.toList
        |> List.foldr
            (\maybeChar acc ->
                Maybe.map2 (::) maybeChar acc
            )
            (Just [])
        |> Maybe.map String.fromList


submitGuess : Model -> ( Model, Cmd Msg )
submitGuess model =
    case currentWord model of
        Nothing ->
            ( { model | message = Just "Fill in all letters first" }, Cmd.none )

        Just word ->
            if not (Words.isValidGuess word) then
                ( { model | message = Just "Not in word list" }, Cmd.none )

            else
                let
                    evaluated =
                        evaluateGuess model.target word

                    newGuesses =
                        model.guesses ++ [ evaluated ]

                    won =
                        String.toUpper word == String.toUpper model.target

                    lost =
                        not won && List.length newGuesses >= maxGuesses

                    newStatus =
                        if won then
                            Won

                        else if lost then
                            Lost

                        else
                            Playing

                    newMessage =
                        if won then
                            Just "You got it!"

                        else if lost then
                            Just ("Out of guesses! The word was " ++ model.target)

                        else
                            Nothing
                in
                ( { model
                    | guesses = newGuesses
                    , current = Array.repeat wordLength Nothing
                    , selected = 0
                    , status = newStatus
                    , message = newMessage
                  }
                , Cmd.none
                )


{-| Standard two-pass Wordle evaluation that correctly handles repeated
letters: exact matches are claimed first, then remaining letters are
matched against what's left of the target's letter pool.
-}
evaluateGuess : String -> String -> EvaluatedGuess
evaluateGuess target guess =
    let
        targetChars =
            String.toUpper target |> String.toList

        guessChars =
            String.toUpper guess |> String.toList

        exactMask =
            List.map2 (==) guessChars targetChars

        remainingTargetPool =
            List.map2 Tuple.pair guessChars exactMask
                |> List.foldl
                    (\( _, isExact ) ( pool, tChars ) ->
                        case tChars of
                            [] ->
                                ( pool, [] )

                            t :: rest ->
                                if isExact then
                                    ( pool, rest )

                                else
                                    ( t :: pool, rest )
                    )
                    ( [], targetChars )
                |> Tuple.first

        step ( letter, isExact ) ( pool, results ) =
            if isExact then
                ( pool, ( letter, Correct ) :: results )

            else if List.member letter pool then
                ( removeFirst letter pool, ( letter, Present ) :: results )

            else
                ( pool, ( letter, Absent ) :: results )
    in
    List.map2 Tuple.pair guessChars exactMask
        |> List.foldl step ( remainingTargetPool, [] )
        |> Tuple.second
        |> List.reverse


removeFirst : a -> List a -> List a
removeFirst value list =
    case list of
        [] ->
            []

        x :: rest ->
            if x == value then
                rest

            else
                x :: removeFirst value rest



-- KEYBOARD STATE (best known result per letter, across all guesses)


keyboardState : Model -> Dict Char LetterResult
keyboardState model =
    let
        rank result =
            case result of
                Absent ->
                    0

                Present ->
                    1

                Correct ->
                    2

        addLetter ( letter, result ) dict =
            case Dict.get letter dict of
                Just existing ->
                    if rank result > rank existing then
                        Dict.insert letter result dict

                    else
                        dict

                Nothing ->
                    Dict.insert letter result dict
    in
    model.guesses
        |> List.concat
        |> List.foldl addLetter Dict.empty



-- SUBSCRIPTIONS


subscriptions : Model -> Sub Msg
subscriptions _ =
    Browser.Events.onKeyDown keyDecoder


keyDecoder : Decoder Msg
keyDecoder =
    Decode.field "key" Decode.string
        |> Decode.map toMsg


toMsg : String -> Msg
toMsg key =
    case String.uncons key of
        Just ( char, "" ) ->
            if Char.isAlpha char then
                LetterKey (Char.toUpper char)

            else
                Ignore

        _ ->
            case key of
                "Backspace" ->
                    Backspace

                "Delete" ->
                    Backspace

                "Enter" ->
                    SubmitGuess

                "ArrowLeft" ->
                    ArrowLeft

                "ArrowRight" ->
                    ArrowRight

                _ ->
                    Ignore



-- VIEW


view : Model -> Html Msg
view model =
    div [ class "app" ]
        [ node "style" [] [ text stylesheet ]
        , div [ class "title" ] [ text "ELM WORDLE" ]
        , div [ class "subtitle" ]
            [ text "Click any cell, then type a letter — fill the row in any order." ]
        , viewMessage model.status model.message
        , viewGrid model
        , viewKeyboard model
        , viewFooter model
        ]


viewMessage : GameStatus -> Maybe String -> Html Msg
viewMessage status maybeMessage =
    case maybeMessage of
        Nothing ->
            div [ class "message message--empty" ] [ text "\u{00A0}" ]

        Just message ->
            div
                [ classList
                    [ ( "message", True )
                    , ( "message--good", status == Won )
                    , ( "message--bad", status == Lost )
                    ]
                ]
                [ text message ]


viewGrid : Model -> Html Msg
viewGrid model =
    let
        emptyRowsCount =
            maxGuesses - List.length model.guesses - 1

        pastRows =
            List.map viewEvaluatedRow model.guesses

        activeRow =
            if List.length model.guesses < maxGuesses then
                [ viewCurrentRow model ]

            else
                []

        blankRows =
            List.repeat (max 0 emptyRowsCount) viewBlankRow
    in
    div [ class "grid" ] (pastRows ++ activeRow ++ blankRows)


viewEvaluatedRow : EvaluatedGuess -> Html Msg
viewEvaluatedRow letters =
    div [ class "row" ] (List.map viewEvaluatedCell letters)


viewEvaluatedCell : ( Char, LetterResult ) -> Html Msg
viewEvaluatedCell ( letter, result ) =
    div
        [ classList
            [ ( "cell", True )
            , ( "cell--correct", result == Correct )
            , ( "cell--present", result == Present )
            , ( "cell--absent", result == Absent )
            ]
        ]
        [ text (String.fromChar letter) ]


viewCurrentRow : Model -> Html Msg
viewCurrentRow model =
    div [ class "row" ]
        (model.current
            |> Array.toList
            |> List.indexedMap (viewInputCell model.selected)
        )


viewInputCell : Int -> Int -> Maybe Char -> Html Msg
viewInputCell selected index maybeChar =
    div
        [ classList
            [ ( "cell", True )
            , ( "cell--input", True )
            , ( "cell--selected", index == selected )
            , ( "cell--filled", maybeChar /= Nothing )
            ]
        , onClick (SelectCell index)
        ]
        [ text (maybeChar |> Maybe.map String.fromChar |> Maybe.withDefault "") ]


viewBlankRow : Html Msg
viewBlankRow =
    div [ class "row" ] (List.repeat wordLength viewBlankCell)


viewBlankCell : Html Msg
viewBlankCell =
    div [ class "cell" ] []


viewKeyboard : Model -> Html Msg
viewKeyboard model =
    let
        states =
            keyboardState model

        rows =
            [ "QWERTYUIOP" |> String.toList
            , "ASDFGHJKL" |> String.toList
            , "ZXCVBNM" |> String.toList
            ]
    in
    div [ class "keyboard" ]
        (List.indexedMap (viewKeyboardRow states) rows)


viewKeyboardRow : Dict Char LetterResult -> Int -> List Char -> Html Msg
viewKeyboardRow states rowIndex letters =
    let
        letterKeys =
            List.map (viewKey states) letters
    in
    div [ class "keyboard-row" ]
        (if rowIndex == 2 then
            letterKeys ++ [ viewBackspaceKey ]

         else if rowIndex == 1 then
            [ div [ class "key key--spacer" ] [] ] ++ letterKeys ++ [ viewEnterKey ]

         else
            letterKeys
        )


viewKey : Dict Char LetterResult -> Char -> Html Msg
viewKey states letter =
    let
        resultClass =
            case Dict.get letter states of
                Just Correct ->
                    "key--correct"

                Just Present ->
                    "key--present"

                Just Absent ->
                    "key--absent"

                Nothing ->
                    ""
    in
    button
        [ class ("key " ++ resultClass)
        , onClick (LetterKey letter)
        ]
        [ text (String.fromChar letter) ]


viewEnterKey : Html Msg
viewEnterKey =
    button [ class "key key--wide", onClick SubmitGuess ] [ text "ENTER" ]


viewBackspaceKey : Html Msg
viewBackspaceKey =
    button [ class "key key--wide", onClick Backspace ] [ text "⌫" ]


viewFooter : Model -> Html Msg
viewFooter model =
    div [ class "footer" ]
        [ button [ class "new-game", onClick NewGame ] [ text "New Game" ]
        , if model.status /= Playing then
            div [ class "guess-count" ]
                [ text (String.fromInt (List.length model.guesses) ++ " / " ++ String.fromInt maxGuesses ++ " guesses") ]

          else
            text ""
        ]



-- MAIN


main : Program () Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }



-- STYLESHEET


stylesheet : String
stylesheet =
    """
* { box-sizing: border-box; }
body {
    background: #121213;
    color: #d7dadc;
    font-family: "Helvetica Neue", Arial, sans-serif;
    margin: 0;
}
.app {
    display: flex;
    flex-direction: column;
    align-items: center;
    padding: 20px 12px 32px;
    max-width: 500px;
    margin: 0 auto;
}
.title {
    font-size: 2rem;
    font-weight: 700;
    letter-spacing: 0.1em;
    border-bottom: 1px solid #3a3a3c;
    width: 100%;
    text-align: center;
    padding-bottom: 12px;
    margin-bottom: 8px;
}
.subtitle {
    color: #818384;
    font-size: 0.85rem;
    text-align: center;
    margin-bottom: 12px;
}
.message {
    min-height: 1.4em;
    font-weight: 600;
    margin-bottom: 12px;
    text-align: center;
}
.message--good { color: #6aaa64; }
.message--bad { color: #ff6961; }
.grid {
    display: flex;
    flex-direction: column;
    gap: 6px;
    margin-bottom: 20px;
}
.row {
    display: flex;
    gap: 6px;
}
.cell {
    width: 52px;
    height: 52px;
    border: 2px solid #3a3a3c;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 1.8rem;
    font-weight: 700;
    text-transform: uppercase;
    user-select: none;
}
.cell--input {
    cursor: pointer;
    border-color: #565758;
}
.cell--input.cell--filled {
    border-color: #818384;
}
.cell--selected {
    border-color: #d7dadc;
    box-shadow: 0 0 0 1px #d7dadc;
}
.cell--correct {
    background: #538d4e;
    border-color: #538d4e;
    color: white;
}
.cell--present {
    background: #b59f3b;
    border-color: #b59f3b;
    color: white;
}
.cell--absent {
    background: #3a3a3c;
    border-color: #3a3a3c;
    color: white;
}
.keyboard {
    display: flex;
    flex-direction: column;
    gap: 8px;
    width: 100%;
    max-width: 480px;
}
.keyboard-row {
    display: flex;
    gap: 6px;
    justify-content: center;
}
.key {
    background: #818384;
    color: #d7dadc;
    border: none;
    border-radius: 4px;
    height: 48px;
    min-width: 32px;
    flex: 1;
    font-weight: 700;
    font-size: 0.95rem;
    text-transform: uppercase;
    cursor: pointer;
}
.key--wide {
    flex: 1.5;
    font-size: 0.7rem;
}
.key--spacer {
    flex: 0.5;
    background: transparent;
    cursor: default;
}
.key--correct { background: #538d4e; color: white; }
.key--present { background: #b59f3b; color: white; }
.key--absent { background: #3a3a3c; color: #818384; }
.footer {
    margin-top: 20px;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 8px;
}
.new-game {
    background: #538d4e;
    color: white;
    border: none;
    border-radius: 4px;
    padding: 10px 20px;
    font-weight: 700;
    cursor: pointer;
    font-size: 0.9rem;
}
.guess-count {
    color: #818384;
    font-size: 0.85rem;
}
"""
