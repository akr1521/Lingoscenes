import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react-native';
import { ExerciseFillBlank } from '@/components/ExerciseFillBlank';
import { exerciseService } from '@/services/exerciseService';
import type { Exercise } from '@/types/database';

jest.mock('expo-haptics', () => ({
  impactAsync: jest.fn(() => Promise.resolve()),
  ImpactFeedbackStyle: { Light: 'light', Medium: 'medium', Heavy: 'heavy' },
}));

jest.mock('@/services/exerciseService', () => ({
  exerciseService: { checkAnswer: jest.fn() },
}));

const checkAnswer = exerciseService.checkAnswer as jest.Mock;

const baseExercise: Exercise = {
  id: 'ex-1',
  story_id: 'story-1',
  scene_id: null,
  type: 'fill_blank',
  question: 'Ich ___ Kaffee.',
  answer: 'trinke',
  options: null,
  explanation: null,
  order_index: 0,
  audio_url: null,
};

function renderExercise(overrides: Partial<Exercise> = {}) {
  const onAnswered = jest.fn();
  const exercise = { ...baseExercise, ...overrides };
  render(<ExerciseFillBlank exercise={exercise} onAnswered={onAnswered} />);
  return { onAnswered, exercise };
}

describe('ExerciseFillBlank', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    checkAnswer.mockReturnValue(false);
  });

  it('splits the question around the blank and renders the surrounding text', () => {
    renderExercise();

    expect(screen.getByText('Ich')).toBeTruthy();
    expect(screen.getByText('Kaffee.')).toBeTruthy();
    expect(screen.getByLabelText('Fill in the blank')).toBeTruthy();
  });

  it('renders no input when the question has no blank marker', () => {
    renderExercise({ question: 'Good morning' });

    expect(screen.getByText('Good morning')).toBeTruthy();
    expect(screen.queryByLabelText('Fill in the blank')).toBeNull();
  });

  it('renders one input per blank marker', () => {
    renderExercise({ question: '___ und ___' });

    expect(screen.getAllByLabelText('Fill in the blank')).toHaveLength(2);
  });

  it('disables the "Check" button until the user types something', () => {
    renderExercise();

    const check = screen.getByRole('button', { name: 'Check' });
    expect(check.props.accessibilityState).toEqual({ disabled: true });

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), '   ');
    expect(screen.getByRole('button', { name: 'Check' }).props.accessibilityState).toEqual({ disabled: true });

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'trinke');
    expect(screen.getByRole('button', { name: 'Check' }).props.accessibilityState?.disabled).toBeFalsy();
  });

  it('checks the answer via exerciseService and reports it to onAnswered', () => {
    checkAnswer.mockReturnValue(true);
    const { onAnswered, exercise } = renderExercise();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'trinke');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(checkAnswer).toHaveBeenCalledWith(exercise, 'trinke');
    expect(onAnswered).toHaveBeenCalledWith('trinke', true);
  });

  it('reports an incorrect answer with correct=false', () => {
    checkAnswer.mockReturnValue(false);
    const { onAnswered } = renderExercise();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'bin');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(onAnswered).toHaveBeenCalledWith('bin', false);
  });

  it('locks the input and hides the Check button after answering', () => {
    renderExercise();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'bin');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(screen.getByLabelText('Fill in the blank').props.editable).toBe(false);
    expect(screen.queryByRole('button', { name: 'Check' })).toBeNull();
  });

  it('shows the correct answer when the response is wrong', () => {
    checkAnswer.mockReturnValue(false);
    renderExercise();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'bin');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(screen.getByText(/Correct answer:/)).toBeTruthy();
    expect(screen.getByText(/trinke/)).toBeTruthy();
  });

  it('does not show the correction when the response is right', () => {
    checkAnswer.mockReturnValue(true);
    renderExercise();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'trinke');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(screen.queryByText(/Correct answer:/)).toBeNull();
  });

  it('shows the explanation after answering when one exists', () => {
    checkAnswer.mockReturnValue(true);
    renderExercise({ explanation: '"trinken" is the verb for drink.' });

    expect(screen.queryByText('"trinken" is the verb for drink.')).toBeNull();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'trinke');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(screen.getByText('"trinken" is the verb for drink.')).toBeTruthy();
  });

  it('reports only one answer even if the input is submitted again', () => {
    const { onAnswered } = renderExercise();

    fireEvent.changeText(screen.getByLabelText('Fill in the blank'), 'bin');
    fireEvent.press(screen.getByRole('button', { name: 'Check' }));

    expect(screen.queryByRole('button', { name: 'Check' })).toBeNull();
    expect(onAnswered).toHaveBeenCalledTimes(1);
  });
});
